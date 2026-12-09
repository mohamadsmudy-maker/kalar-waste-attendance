// lib/screens/admin/dashboard_screen.dart
//
// 📊 داشبۆردی ئامار — بە چاو ببینە:
//   • کۆی کرێکار و شۆفێر (ژمارەی کەس)
//   • «ژمارە بەپێی ڕۆژی هاتن»: کۆی ڕۆژانی کاری هەمووان ÷ ٣٠
//     (بۆ نموونە ٣٠٠٠ ڕۆژ ÷ ٣٠ = ١٠٠ کرێکاری تەواو)
//   • ڕێژەی ئامادەبوون، ژمارەی کەس و مووچە بەپێی مانگ
// داتاکە لە لیستی مووچەی هەر مانگێکە (payroll) — هەمان ژمارەکانی Excel.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/file_export.dart';
import '../../services/dashboard_data.dart';
import '../../services/dashboard_pdf.dart';
import '../../services/payroll_excel.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';

class StatsDashboardScreen extends StatefulWidget {
  const StatsDashboardScreen({super.key, this.loader});

  /// بۆ تاقیکردنەوە
  final Future<List<PayrollRow>> Function(DateTime month)? loader;

  @override
  State<StatsDashboardScreen> createState() => _StatsDashboardScreenState();
}

class _StatsDashboardScreenState extends State<StatsDashboardScreen> {
  static const _monthNames = [
    'کانوونی ٢', 'شوبات', 'ئازار', 'نیسان', 'ئایار', 'حوزەیران',
    'تەممووز', 'ئاب', 'ئەیلوول', 'تشرینی ١', 'تشرینی ٢', 'کانوونی ١',
  ];

  int _span = 6;
  List<MonthSummary>? _months;
  int _sel = 0; // مانگی هەڵبژێردراو (index)
  bool _error = false;
  bool _exporting = false;

  Future<void> _exportPdf() async {
    final months = _months;
    if (months == null) return;
    setState(() => _exporting = true);
    try {
      final bytes = await DashboardPdf.build(months, months[_sel], monthName: _mName);
      final m = months[_sel].month;
      final saved = await exportFile(bytes, 'amar_${m.year}_${m.month.toString().padLeft(2, '0')}.pdf',
          mime: 'application/pdf', subject: 'ڕاپۆرتی ئامار');
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا لە Downloads: $saved');
    } catch (e) {
      debugPrint('⚠️ dashboard pdf: $e');
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = false;
      _months = null;
    });
    final now = DateTime.now();
    final months = [for (var i = _span - 1; i >= 0; i--) DateTime(now.year, now.month - i)];
    try {
      final load = widget.loader ?? AttendanceService.payroll;
      final rows = await Future.wait(months.map(load));
      final list = [for (var i = 0; i < months.length; i++) MonthSummary(months[i], rows[i])];
      // مانگە بەتاڵەکانی سەرەتا لادەبرێن
      while (list.length > 1 && list.first.empty) {
        list.removeAt(0);
      }
      if (!mounted) return;
      setState(() {
        _months = list;
        // مانگی ئێستا هێشتا تەواو نەبووە: مانگی پێشوو هەڵدەبژێردرێت
        _sel = list.length > 1 && _isCurrent(list.last.month) ? list.length - 2 : list.length - 1;
      });
    } catch (e) {
      debugPrint('⚠️ dashboard: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  String _mName(DateTime m) => _monthNames[m.month - 1];
  bool _isCurrent(DateTime m) {
    final n = DateTime.now();
    return m.year == n.year && m.month == n.month;
  }

  static String _num(num v, {int digits = 0}) {
    final s = v.toStringAsFixed(digits);
    final parts = s.split('.');
    final b = StringBuffer();
    final i = parts[0];
    for (var k = 0; k < i.length; k++) {
      if (k > 0 && (i.length - k) % 3 == 0) b.write(',');
      b.write(i[k]);
    }
    return parts.length > 1 && parts[1].replaceAll('0', '').isNotEmpty ? '$b.${parts[1]}' : b.toString();
  }

  static String _money(num v) {
    if (v >= 1e9) return '${_num(v / 1e9, digits: 2)} ملیار';
    if (v >= 1e6) return '${_num(v / 1e6, digits: 1)} ملیۆن';
    return _num(v);
  }

  static String _pct(double? r) => r == null ? '—' : '${(r * 100).round()}٪';

  @override
  Widget build(BuildContext context) {
    final months = _months;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF2F5F3),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3326),
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          title: const Text('داشبۆردی ئامار', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            PopupMenuButton<int>(
              tooltip: 'ماوە',
              icon: const Icon(Icons.date_range_rounded),
              initialValue: _span,
              onSelected: (v) {
                _span = v;
                _load();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 3, child: Text('٣ مانگی کۆتایی')),
                PopupMenuItem(value: 6, child: Text('٦ مانگی کۆتایی')),
                PopupMenuItem(value: 12, child: Text('١٢ مانگی کۆتایی')),
              ],
            ),
            IconButton(
              tooltip: 'ڕاپۆرتی PDF',
              onPressed: _months == null || _exporting ? null : _exportPdf,
              icon: _exporting
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.picture_as_pdf_rounded),
            ),
            IconButton(onPressed: _load, tooltip: 'نوێکردنەوە', icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: _error
            ? attErrorView('نەتوانرا بار بکرێت', _load)
            : months == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(onRefresh: _load, child: _body(months)),
      ),
    );
  }

  Widget _body(List<MonthSummary> months) {
    final m = months[_sel];
    final w = m.job('worker'), d = m.job('driver');
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 760;
      final pad = wide ? 22.0 : 12.0;
      // کۆمپیوتەر: ناوەڕۆک لە ناوەڕاست، زۆر پان نابێت
      final side = c.maxWidth > 1180 ? (c.maxWidth - 1140) / 2 : pad;
      return ListView(
        padding: EdgeInsets.fromLTRB(side, 12, side, 30),
        children: [
          // ── هەڵبژاردنی مانگ ──
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (var i = months.length - 1; i >= 0; i--)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text('${_mName(months[i].month)} ${months[i].month.year}'
                        '${_isCurrent(months[i].month) ? ' (تا ئێستا)' : ''}'),
                    selected: _sel == i,
                    showCheckmark: false,
                    selectedColor: AppColors.brand,
                    labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _sel == i ? Colors.white : Colors.black87),
                    backgroundColor: Colors.white,
                    side: BorderSide(color: _sel == i ? AppColors.brand : const Color(0xFFE3E9E5)),
                    onSelected: (_) => setState(() => _sel = i),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),

          // ── کۆی مووچەی هەموو ستاف: مانگی هەڵبژێردراو + هەموو مانگەکان ──
          _PayrollTotalCard(
            months: months,
            selected: _sel,
            label: (x) => '${_mName(x)} ${x.year}${_isCurrent(x) ? ' (تا ئێستا)' : ''}',
            fmt: _num,
            onSelect: (i) => setState(() => _sel = i),
          ),
          const SizedBox(height: 6),

          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('کورتەی مانگ', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5)),
              Text('ژمارەکانی ئەو مانگەی لە سەرەوە هەڵتبژاردووە', style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
            ]),
          ),
          // ── سەرپەڕە: کرێکار و شۆفێر ──
          _Hero(
            title: '${_mName(m.month)} ${m.month.year}${_isCurrent(m.month) ? ' — تا ئەمڕۆ' : ''}',
            workers: w,
            drivers: d,
          ),
          const SizedBox(height: 12),

          // ── کارتە بچووکەکان ──
          GridView.count(
            crossAxisCount: wide ? 4 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: wide ? 2.0 : 1.45,
            children: [
              _Tile(
                icon: Icons.percent_rounded,
                color: AppColors.brand,
                label: 'ئامادەبوونی کرێکاران',
                value: _pct(w.rate),
                note: '${_num(w.days)} ڕۆژی کار لە ${w.count} کرێکار',
              ),
              _Tile(
                icon: Icons.percent_rounded,
                color: attBlue,
                label: 'ئامادەبوونی شۆفێران',
                value: _pct(d.rate),
                note: '${_num(d.days)} ڕۆژی کار لە ${d.count} شۆفێر',
              ),
              _Tile(
                icon: Icons.payments_rounded,
                color: const Color(0xFF7B3FB5),
                label: 'مووچەی کرێکار و شۆفێر',
                value: _money(w.salary + d.salary),
                note: 'دینار',
              ),
              _Tile(
                icon: Icons.person_rounded,
                color: attOrange,
                label: 'تێکڕای مووچەی کرێکارێک',
                value: w.count == 0 ? '—' : _money(w.salary / w.count),
                note: 'دینار لەم مانگەدا',
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── مووچە بەپێی پیشە (بازنەیی) ──
          _SalaryDonutCard(month: m, money: _money, fmt: _num),
          const SizedBox(height: 12),

          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('بەراوردی مانگەکان', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5)),
              Text('دەست لە ستوونی هەر مانگێک بدە بۆ بینینی کورتەکەی', style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
            ]),
          ),
          // ── چارتەکان ──
          _ChartCard(
            title: 'ژمارەی کرێکاران بەپێی مانگ',
            subtitle: 'ژمارەی کەس لە لیست، و ژمارەیان بەپێی ڕۆژی هاتن (کۆی ڕۆژەکان دابەش 30)',
            legend: const [('لە لیست', Color(0xFFB9D9C6)), ('بەپێی ڕۆژی هاتن', AppColors.brand)],
            groups: [
              for (final x in months)
                _BarGroup(_mName(x.month), [x.job('worker').count.toDouble(), x.job('worker').equivalent],
                    [const Color(0xFFB9D9C6), AppColors.brand], [_num(x.job('worker').count), _num(x.job('worker').equivalent)]),
            ],
            selected: _sel,
            onSelect: (i) => setState(() => _sel = i),
          ),
          const SizedBox(height: 12),
          _ChartCard(
            title: 'ژمارەی شۆفێران بەپێی مانگ',
            subtitle: 'ژمارەی کەس لە لیست، و ژمارەیان بەپێی ڕۆژی هاتن',
            legend: const [('لە لیست', Color(0xFFBFD3F2)), ('بەپێی ڕۆژی هاتن', attBlue)],
            groups: [
              for (final x in months)
                _BarGroup(_mName(x.month), [x.job('driver').count.toDouble(), x.job('driver').equivalent],
                    [const Color(0xFFBFD3F2), attBlue], [_num(x.job('driver').count), _num(x.job('driver').equivalent)]),
            ],
            selected: _sel,
            onSelect: (i) => setState(() => _sel = i),
          ),
          const SizedBox(height: 12),
          _LineChartCard(
            title: 'ڕێژەی ئامادەبوون بەپێی مانگ',
            subtitle: 'ژمارە بەپێی ڕۆژی هاتن، دابەش ژمارەی کەس',
            labels: [for (final x in months) _mName(x.month)],
            series: [
              ('کرێکار', AppColors.brand, [for (final x in months) x.job('worker').rate]),
              ('شۆفێر', attBlue, [for (final x in months) x.job('driver').rate]),
            ],
            selected: _sel,
            onSelect: (i) => setState(() => _sel = i),
          ),
          const SizedBox(height: 12),
          _StackedCard(
            title: 'مووچە بەپێی مانگ و پیشە',
            subtitle: 'کۆی وەرگیراوی هەموو کارمەندان (دینار)',
            months: months,
            label: _mName,
            money: _money,
            selected: _sel,
            onSelect: (i) => setState(() => _sel = i),
          ),
          const SizedBox(height: 12),

          // ── خشتەی هەموو مانگەکان ──
          _TableCard(months: months, mName: _mName, fmt: _num, money: _money, pct: _pct),
          const SizedBox(height: 10),
          const Text(
            'تێبینی: «بەپێی ڕۆژی هاتن» = کۆی ڕۆژانی کاری هەمووان دابەش 30. ئەگەر کەسێک لە هەردوو شەفت بێت، ڕۆژەکانی هەر شەفتێک جیا هەژمار دەکرێن. '
            'ژمارەکان لە لیستی مووچەوەن، بۆیە تا چاودێران ئامادەبوون نەنێرن تەواو نین.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      );
    });
  }
}

/// سەرپەڕەی سەوز: کرێکار و شۆفێر (کەس و بەپێی ڕۆژ)
class _Hero extends StatelessWidget {
  const _Hero({required this.title, required this.workers, required this.drivers});

  final String title;
  final JobMonth workers, drivers;

  @override
  Widget build(BuildContext context) {
    Widget block(String label, IconData icon, JobMonth j) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, size: 18, color: Colors.white70),
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 4),
              Text(_StatsDashboardScreenState._num(j.count),
                  style: const TextStyle(
                      fontFamily: AppTheme.display, color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1.2)),
              Text('${_StatsDashboardScreenState._num(j.equivalent, digits: 1)} بەپێی ڕۆژی هاتن',
                  style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: j.rate ?? 0,
                  minHeight: 6,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
              ),
            ]),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF06221A), Color(0xFF0B3326), Color(0xFF1A6046)],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title,
            style: const TextStyle(
                fontFamily: AppTheme.display, color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Row(children: [
          block('کرێکار', Icons.cleaning_services_rounded, workers),
          const SizedBox(width: 10),
          block('شۆفێر', Icons.local_shipping_rounded, drivers),
        ]),
      ]),
    );
  }
}

/// 💰 کۆی مووچەی هەموو ستاف: ژمارەی تەواو بە دینار بۆ مانگی هەڵبژێردراو، جیاوازی لەگەڵ مانگی پێشوو،
/// و لیستی هەموو مانگەکان (دەست لێدان مانگەکە هەڵدەبژێرێت).
class _PayrollTotalCard extends StatelessWidget {
  const _PayrollTotalCard(
      {required this.months, required this.selected, required this.label, required this.fmt, required this.onSelect});

  final List<MonthSummary> months;
  final int selected;
  final String Function(DateTime) label;
  final String Function(num, {int digits}) fmt;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final m = months[selected];
    final prev = selected > 0 ? months[selected - 1] : null;
    final diff = prev == null || prev.salary == 0 ? null : m.salary - prev.salary;
    final max = months.fold<num>(1, (a, x) => x.salary > a ? x.salary : a);
    final up = (diff ?? 0) >= 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE3E9E5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('کۆی مووچەی هەموو ستاف',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: AppColors.muted)),
        const SizedBox(height: 2),
        Text(label(m.month), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(fmt(m.salary),
                style: const TextStyle(
                    fontFamily: AppTheme.display,
                    fontSize: 38,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0B3326),
                    height: 1.1)),
            const SizedBox(width: 8),
            const Text('دینار', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.muted)),
          ]),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('${fmt(m.people)} کەس لە لیستی مووچە',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.muted)),
          if (diff != null && diff != 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: (up ? attRed : attGreen).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${up ? '▲' : '▼'} ${fmt(diff.abs())} ${up ? 'زیاتر' : 'کەمتر'} لە ${label(prev!.month)}',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: up ? attRed : attGreen),
              ),
            ),
        ]),
        if (months.length > 1) ...[
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 6),
          for (var i = months.length - 1; i >= 0; i--)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onSelect(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Row(children: [
                  SizedBox(
                    width: 118,
                    child: Text(label(months[i].month),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: i == selected ? FontWeight.w900 : FontWeight.w600,
                            color: i == selected ? const Color(0xFF0B3326) : Colors.black87)),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: (months[i].salary / max).toDouble(),
                        minHeight: 8,
                        backgroundColor: const Color(0xFFEFF3F1),
                        valueColor: AlwaysStoppedAnimation(i == selected ? AppColors.brand : const Color(0xFFB9D9C6)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 104,
                    child: Text(months[i].empty ? '—' : fmt(months[i].salary),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: i == selected ? FontWeight.w900 : FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                ]),
              ),
            ),
        ],
      ]),
    );
  }
}

/// کارتی ژمارەیەک
class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.color, required this.label, required this.value, required this.note});

  final IconData icon;
  final Color color;
  final String label, value, note;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 17, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black54, height: 1.3)),
            ),
          ]),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value,
                style: TextStyle(fontFamily: AppTheme.display, fontSize: 24, fontWeight: FontWeight.w800, color: color)),
          ),
          Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Colors.black45)),
        ]),
      );
}

/// ستوونێکی چارت (یەک مانگ، یەک یان چەند بەها)
class _BarGroup {
  const _BarGroup(this.label, this.values, this.colors, this.texts);

  final String label;
  final List<double> values;
  final List<Color> colors;
  final List<String> texts;
}

/// چارتی ستوونی بە دەست دروستکراو (بێ کتێبخانە)
class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.subtitle,
    required this.legend,
    required this.groups,
    required this.selected,
    required this.onSelect,
  });

  final String title, subtitle;
  final List<(String, Color)> legend;
  final List<_BarGroup> groups;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final max =
        groups.fold<double>(0, (a, g) => g.values.fold<double>(a, (b, v) => v > b ? v : b)).clamp(1, double.infinity);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        if (legend.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 14, children: [
            for (final (l, c) in legend)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 4),
                Text(l, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
          ]),
        ],
        const SizedBox(height: 12),
        SizedBox(
          height: 170,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < groups.length; i++)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onSelect(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i == selected ? const Color(0xFFF2F5F3) : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Expanded(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          for (var k = 0; k < groups[i].values.length; k++)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                                child: LayoutBuilder(builder: (context, bc) {
                                  final h = (bc.maxHeight - 24) * (groups[i].values[k] / max).clamp(0, 1);
                                  return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(groups[i].texts[k],
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: i == selected ? Colors.black87 : Colors.black54)),
                                    ),
                                    const SizedBox(height: 2),
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 350),
                                      curve: Curves.easeOutCubic,
                                      height: h < 2 && groups[i].values[k] > 0 ? 2 : h,
                                      decoration: BoxDecoration(
                                        color: groups[i].colors[k],
                                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                      ),
                                    ),
                                  ]);
                                }),
                              ),
                            ),
                        ]),
                      ),
                      const SizedBox(height: 4),
                      Text(groups[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: i == selected ? FontWeight.w900 : FontWeight.w600,
                              color: i == selected ? AppColors.brand : Colors.black54)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// خشتەی کورتی هەموو مانگەکان
class _TableCard extends StatelessWidget {
  const _TableCard({required this.months, required this.mName, required this.fmt, required this.money, required this.pct});

  final List<MonthSummary> months;
  final String Function(DateTime) mName;
  final String Function(num, {int digits}) fmt;
  final String Function(num) money;
  final String Function(double?) pct;

  @override
  Widget build(BuildContext context) {
    const head = TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: Colors.black54);
    const cell = TextStyle(fontWeight: FontWeight.w700, fontSize: 13);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('خشتەی مانگەکان', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowHeight: 38,
            dataRowMinHeight: 38,
            dataRowMaxHeight: 42,
            horizontalMargin: 4,
            columnSpacing: 18,
            columns: const [
              DataColumn(label: Text('مانگ', style: head)),
              DataColumn(label: Text('کرێکار', style: head), numeric: true),
              DataColumn(label: Text('بەپێی ڕۆژ', style: head), numeric: true),
              DataColumn(label: Text('ئامادەبوون', style: head), numeric: true),
              DataColumn(label: Text('شۆفێر', style: head), numeric: true),
              DataColumn(label: Text('بەپێی ڕۆژ', style: head), numeric: true),
              DataColumn(label: Text('مووچەی کرێکار', style: head), numeric: true),
              DataColumn(label: Text('مووچەی شۆفێر', style: head), numeric: true),
              DataColumn(label: Text('مووچەی چاودێر', style: head), numeric: true),
              DataColumn(label: Text('مووچەی ستاف', style: head), numeric: true),
              DataColumn(label: Text('کۆی مووچە', style: head), numeric: true),
            ],
            rows: [
              for (final m in months.reversed)
                DataRow(cells: [
                  DataCell(Text('${mName(m.month)} ${m.month.year}', style: cell)),
                  DataCell(Text(fmt(m.job('worker').count), style: cell)),
                  DataCell(Text(fmt(m.job('worker').equivalent, digits: 1),
                      style: cell.copyWith(color: AppColors.brand, fontWeight: FontWeight.w900))),
                  DataCell(Text(pct(m.job('worker').rate), style: cell)),
                  DataCell(Text(fmt(m.job('driver').count), style: cell)),
                  DataCell(Text(fmt(m.job('driver').equivalent, digits: 1),
                      style: cell.copyWith(color: attBlue, fontWeight: FontWeight.w900))),
                  for (final (j, _, _) in dashJobs) DataCell(Text(money(m.job(j).salary), style: cell)),
                  DataCell(Text(money(m.salary), style: cell.copyWith(fontWeight: FontWeight.w900))),
                ]),
            ],
          ),
        ),
      ]),
    );
  }
}

/// مووچە بەپێی پیشە: بازنەی ڕەنگاوڕەنگ + لیست
class _SalaryDonutCard extends StatelessWidget {
  const _SalaryDonutCard({required this.month, required this.money, required this.fmt});

  final MonthSummary month;
  final String Function(num) money;
  final String Function(num, {int digits}) fmt;

  @override
  Widget build(BuildContext context) {
    final total = month.salary;
    final parts = [
      for (final (j, name, c) in dashJobs)
        if (month.job(j).salary > 0) (name, c, month.job(j).salary, month.job(j).count),
    ];
    final donut = SizedBox(
      width: 150,
      height: 150,
      child: Stack(alignment: Alignment.center, children: [
        CustomPaint(
          size: const Size(150, 150),
          painter: _DonutPainter([for (final p in parts) (p.$3.toDouble(), p.$2)]),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('کۆی گشتی', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
          Text(money(total), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        ]),
      ]),
    );
    final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (name, c, v, n) in parts)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4))),
            const SizedBox(width: 8),
            Expanded(
              child: Text('$name  ($n کەس)', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            ),
            Text(money(v), style: TextStyle(fontWeight: FontWeight.w900, color: c)),
            const SizedBox(width: 8),
            SizedBox(
              width: 40,
              child: Text(total == 0 ? '' : '${(v / total * 100).round()}٪',
                  textAlign: TextAlign.end, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ),
          ]),
        ),
      if (parts.isEmpty) const Text('هێشتا مووچە بۆ ئەم مانگە نییە', style: TextStyle(color: Colors.black54)),
    ]);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('مووچە بەپێی هەموو ستاف', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        const Text('کرێکار، شۆفێر، چاودێر و ستافی ئیدارە', style: TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, c) => c.maxWidth >= 520
              ? Row(children: [
                  donut,
                  const SizedBox(width: 32),
                  Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: list))),
                ])
              : Column(children: [donut, const SizedBox(height: 12), list]),
        ),
      ]),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.parts);

  final List<(double, Color)> parts;

  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold<double>(0, (a, p) => a + p.$1);
    final rect = Rect.fromLTWH(12, 12, size.width - 24, size.height - 24);
    final bg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..color = const Color(0xFFEDF1EE);
    canvas.drawArc(rect, 0, math.pi * 2, false, bg);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final (v, c) in parts) {
      final sweep = v / total * math.pi * 2;
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.butt
        ..color = c;
      canvas.drawArc(rect, start, math.max(0, sweep - 0.03), false, p);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.parts != parts;
}

/// چارتی هێڵی (ڕێژەی ئامادەبوون)
class _LineChartCard extends StatelessWidget {
  const _LineChartCard({
    required this.title,
    required this.subtitle,
    required this.labels,
    required this.series,
    required this.selected,
    required this.onSelect,
  });

  final String title, subtitle;
  final List<String> labels;
  final List<(String, Color, List<double?>)> series;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 6),
        Wrap(spacing: 14, children: [
          for (final (l, c, _) in series)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 14, height: 4, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 4),
              Text(l, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
        ]),
        const SizedBox(height: 10),
        SizedBox(
          height: 180,
          child: LayoutBuilder(builder: (context, c) {
            final step = c.maxWidth / labels.length;
            return GestureDetector(
              onTapDown: (d) {
                var i = (d.localPosition.dx / step).floor().clamp(0, labels.length - 1);
                if (rtl) i = labels.length - 1 - i;
                onSelect(i);
              },
              child: CustomPaint(
                size: Size(c.maxWidth, 180),
                painter: _LinePainter(labels: labels, series: series, selected: selected, rtl: rtl),
              ),
            );
          }),
        ),
      ]),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.labels, required this.series, required this.selected, required this.rtl});

  final List<String> labels;
  final List<(String, Color, List<double?>)> series;
  final int selected;
  final bool rtl;

  void _text(Canvas canvas, String t, Offset at, {double size = 10.5, Color color = Colors.black54, bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(
          fontFamily: AppTheme.display,
          fontFamilyFallback: AppTheme.fallback,
          fontSize: size,
          color: color,
          fontWeight: bold ? FontWeight.w800 : null,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const top = 14.0, bottom = 22.0;
    final h = size.height - top - bottom;
    final step = size.width / labels.length;
    double x(int i) => rtl ? size.width - (i + .5) * step : (i + .5) * step;
    double y(double v) => top + h * (1 - v.clamp(0, 1));
    // هێڵە یارمەتیدەرەکان: 0، 50، 100٪
    final grid = Paint()
      ..color = const Color(0xFFE8EDEA)
      ..strokeWidth = 1;
    for (final v in [0.0, .5, 1.0]) {
      canvas.drawLine(Offset(0, y(v)), Offset(size.width, y(v)), grid);
    }
    // ستوونی هەڵبژێردراو
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x(selected), size.height / 2), width: step - 6, height: size.height),
          const Radius.circular(10)),
      Paint()..color = const Color(0xFFF2F5F3),
    );
    for (final (si, (_, c, vals)) in series.indexed) {
      final path = Path();
      var started = false;
      for (var i = 0; i < vals.length; i++) {
        final v = vals[i];
        if (v == null) continue;
        final p = Offset(x(i), y(v));
        started ? path.lineTo(p.dx, p.dy) : path.moveTo(p.dx, p.dy);
        started = true;
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round,
      );
      for (var i = 0; i < vals.length; i++) {
        final v = vals[i];
        if (v == null) continue;
        final p = Offset(x(i), y(v));
        canvas.drawCircle(p, 5, Paint()..color = Colors.white);
        canvas.drawCircle(p, 3.5, Paint()..color = c);
        if (i == selected) {
          // یەکەم هێڵ: ژمارە لە خوارەوە، ئەوانی تر لە سەرەوە (بۆ ئەوەی بەسەر یەکدا نەکەون)
          _text(canvas, '${(v * 100).round()}٪', p + Offset(0, si == 0 ? 13 : -13), color: c, bold: true);
        }
      }
    }
    for (var i = 0; i < labels.length; i++) {
      _text(canvas, labels[i], Offset(x(i), size.height - 8),
          color: i == selected ? AppColors.brand : Colors.black54, bold: i == selected);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.selected != selected || old.series != series;
}

/// ستوونی چینکراو: مووچەی هەر مانگێک بەپێی پیشە
class _StackedCard extends StatelessWidget {
  const _StackedCard({
    required this.title,
    required this.subtitle,
    required this.months,
    required this.label,
    required this.money,
    required this.selected,
    required this.onSelect,
  });

  final String title, subtitle;
  final List<MonthSummary> months;
  final String Function(DateTime) label;
  final String Function(num) money;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final max = months.fold<double>(1, (a, m) => m.salary > a ? m.salary.toDouble() : a);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 6),
        Wrap(spacing: 14, children: [
          for (final (_, name, c) in dashJobs)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 4),
              Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 190,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < months.length; i++)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onSelect(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: i == selected ? const Color(0xFFF2F5F3) : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: LayoutBuilder(builder: (context, bc) {
                      final avail = bc.maxHeight - 48;
                      final m = months[i];
                      return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(money(m.salary),
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: i == selected ? Colors.black87 : Colors.black54)),
                        ),
                        const SizedBox(height: 2),
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                          child: Column(children: [
                            // سەرەوە بۆ خوارەوە: ستاف، چاودێر، شۆفێر، کرێکار
                            for (final (j, _, c) in dashJobs.reversed)
                              Container(height: avail * (m.job(j).salary / max), color: c),
                          ]),
                        ),
                        const SizedBox(height: 4),
                        Text(label(m.month),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: i == selected ? FontWeight.w900 : FontWeight.w600,
                                color: i == selected ? AppColors.brand : Colors.black54)),
                      ]);
                    }),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}
