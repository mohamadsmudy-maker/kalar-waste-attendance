// lib/screens/admin/dashboard_screen.dart
//
// 📊 داشبۆردی ئامار — بە چاو ببینە:
//   • کۆی کرێکار و شۆفێر (ژمارەی کەس)
//   • «ژمارە بەپێی ڕۆژی هاتن»: کۆی ڕۆژانی کاری هەمووان ÷ ٣٠
//     (بۆ نموونە ٣٠٠٠ ڕۆژ ÷ ٣٠ = ١٠٠ کرێکاری تەواو)
//   • ڕێژەی ئامادەبوون، ژمارەی کەس و مووچە بەپێی مانگ
// داتاکە لە لیستی مووچەی هەر مانگێکە (payroll) — هەمان ژمارەکانی Excel.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/payroll_excel.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';

/// کورتەی یەک پیشە لە یەک مانگدا
class JobMonth {
  JobMonth();

  final Set<int> people = {};
  num days = 0;
  num salary = 0;

  int get count => people.length;

  /// ژمارەی کەس بەپێی ڕۆژی هاتن (ڕۆژەکان ÷ ٣٠)
  double get equivalent => days / 30;

  /// ڕێژەی ئامادەبوون: ژمارە بەپێی ڕۆژ ÷ ژمارەی کەس
  double? get rate => count == 0 ? null : (equivalent / count).clamp(0, 1).toDouble();
}

/// کورتەی مانگێک
class MonthSummary {
  MonthSummary(this.month, List<PayrollRow> rows) {
    for (final r in rows) {
      final j = by.putIfAbsent(r.job, JobMonth.new);
      j.people.add(r.workerId);
      j.days += r.workDays;
      j.salary += r.net;
      salary += r.net;
    }
  }

  final DateTime month;
  final Map<String, JobMonth> by = {};
  num salary = 0;

  JobMonth job(String j) => by[j] ?? JobMonth();
  bool get empty => by.isEmpty;
}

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
          backgroundColor: const Color(0xFF053D20),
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
      return ListView(
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 30),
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

          // ── سەرپەڕە: کرێکار و شۆفێر ──
          _Hero(
            title: '${_mName(m.month)} ${m.month.year}${_isCurrent(m.month) ? ' — تا ئەمڕۆ' : ''}',
            workers: w,
            drivers: d,
            salary: _money(m.salary),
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
                icon: Icons.cleaning_services_rounded,
                color: AppColors.brand,
                label: 'کرێکار بەپێی ڕۆژی هاتن',
                value: _num(w.equivalent, digits: 1),
                note: '${_num(w.days)} ڕۆژ ÷ 30',
              ),
              _Tile(
                icon: Icons.local_shipping_rounded,
                color: attBlue,
                label: 'شۆفێر بەپێی ڕۆژی هاتن',
                value: _num(d.equivalent, digits: 1),
                note: '${_num(d.days)} ڕۆژ ÷ 30',
              ),
              _Tile(
                icon: Icons.percent_rounded,
                color: attOrange,
                label: 'ئامادەبوونی کرێکاران',
                value: _pct(w.rate),
                note: 'لە ${w.count} کرێکار',
              ),
              _Tile(
                icon: Icons.payments_rounded,
                color: const Color(0xFF7B3FB5),
                label: 'مووچەی کرێکار و شۆفێر',
                value: _money(w.salary + d.salary),
                note: 'دینار',
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── چارتەکان ──
          _ChartCard(
            title: 'ژمارەی کرێکاران بەپێی مانگ',
            subtitle: 'ژمارەی کەس لە لیست، و ژمارەیان بەپێی ڕۆژی هاتن (ڕۆژ ÷ 30)',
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
          _ChartCard(
            title: 'ڕێژەی ئامادەبوونی کرێکاران',
            subtitle: 'بەپێی ڕۆژی هاتن ÷ ژمارەی کرێکار',
            legend: const [],
            maxValue: 1,
            groups: [
              for (final x in months)
                _BarGroup(_mName(x.month), [x.job('worker').rate ?? 0], [attOrange], [_pct(x.job('worker').rate)]),
            ],
            selected: _sel,
            onSelect: (i) => setState(() => _sel = i),
          ),
          const SizedBox(height: 12),
          _ChartCard(
            title: 'مووچە بەپێی مانگ',
            subtitle: 'کۆی وەرگیراوی هەموو کارمەندان (دینار)',
            legend: const [],
            groups: [
              for (final x in months)
                _BarGroup(_mName(x.month), [x.salary.toDouble()], [const Color(0xFF7B3FB5)], [_money(x.salary)]),
            ],
            selected: _sel,
            onSelect: (i) => setState(() => _sel = i),
          ),
          const SizedBox(height: 12),

          // ── خشتەی هەموو مانگەکان ──
          _TableCard(months: months, mName: _mName, fmt: _num, money: _money, pct: _pct),
          const SizedBox(height: 10),
          const Text(
            'تێبینی: «بەپێی ڕۆژی هاتن» = کۆی ڕۆژانی کاری هەمووان ÷ 30. ئەگەر کەسێک لە هەردوو شەفت بێت، ڕۆژەکانی هەر شەفتێک جیا هەژمار دەکرێن. '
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
  const _Hero({required this.title, required this.workers, required this.drivers, required this.salary});

  final String title;
  final JobMonth workers, drivers;
  final String salary;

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
          colors: [Color(0xFF053D20), Color(0xFF0A7C3E), Color(0xFF16A35A)],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontFamily: AppTheme.display, color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            const Text('کۆی مووچە', style: TextStyle(color: Colors.white70, fontSize: 12)),
            Text(salary, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
        ]),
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
    this.maxValue,
  });

  final String title, subtitle;
  final List<(String, Color)> legend;
  final List<_BarGroup> groups;
  final int selected;
  final ValueChanged<int> onSelect;
  final double? maxValue;

  @override
  Widget build(BuildContext context) {
    final max = maxValue ??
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
              DataColumn(label: Text('مووچە', style: head), numeric: true),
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
                  DataCell(Text(money(m.salary), style: cell)),
                ]),
            ],
          ),
        ),
      ]),
    );
  }
}
