// lib/screens/admin/dashboard_screen.dart
//
// 📊 داشبۆردی ئامار
//   • سەرپەڕە: کۆی مووچەی هەموو ستاف + هێڵی مانگەکان (دەست لێدان = هەڵبژاردن)
//   • ڕاستگۆیی داتا: مانگی داخراو تەواوە (مووچەکەی هەڵگیراوە). مانگی کراوە بە لیستە
//     نێردراوەکانی دەپێورێت: ئەگەر ناتەواو بێت نیشانە دەکرێت و بەراورد ناکرێت؛
//     مانگەکانی پێش دەستپێکردنی سیستەم پیشان نادرێن.
//   • هێزی کار (کرێکار و شۆفێر)، پێکهاتەی مووچە، ڕەوتی مانگەکان، خشتە.
// «بەپێی ڕۆژی هاتن» = کۆی ڕۆژانی کاری هەمووان ÷ ٣٠.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/file_export.dart';
import '../../services/dashboard_data.dart';
import '../../services/dashboard_pdf.dart';
import '../../services/month_lists.dart';
import '../../services/ops_service.dart' show ClosedMonth, MonthLock;
import '../../services/payroll_excel.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';

/// دۆخی داتای ئامادەبوونی مانگێک
enum DataQuality { complete, partial, none }

/// ئەوەی لەسەر ئامادەبوونی مانگێک دەزانرێت
class _Coverage {
  const _Coverage({this.known = false, this.closed = false, this.days = 0, this.workDays = 0, this.lists});

  /// false = نەتوانرا بپشکنرێت (ژمارەکان هەر پیشان دەدرێن)
  final bool known;
  final bool closed;

  /// ڕۆژانی تۆمارکراو لە ڕۆژانی کار
  final int days, workDays;

  /// لیستە نێردراو و نەنێردراوەکانی مانگی کراوە
  final MonthLists? lists;

  DataQuality get quality {
    if (!known || closed) return DataQuality.complete;
    if (days == 0) return DataQuality.none;
    // ڕۆژێک کە تەنها یەک تیم لیستی ناردبێت ڕۆژی تەواو نییە، بۆیە لیستەکان دەژمێردرێن نەک ڕۆژەکان
    final l = lists;
    final enough = l == null || l.expected == 0 || l.imported ? days >= workDays * .6 : l.covered >= .95;
    return enough ? DataQuality.complete : DataQuality.partial;
  }
}

class StatsDashboardScreen extends StatefulWidget {
  const StatsDashboardScreen({super.key, this.loader, this.coverage, this.closed, this.lists});

  /// بۆ تاقیکردنەوە
  final Future<List<PayrollRow>> Function(DateTime month)? loader;

  /// بۆ تاقیکردنەوە: ڕۆژانی تۆمارکراو بەپێی مانگ
  final Future<Map<DateTime, int>> Function(DateTime from, DateTime to)? coverage;

  /// بۆ تاقیکردنەوە: مانگە داخراوەکان
  final Future<List<ClosedMonth>> Function()? closed;

  /// بۆ تاقیکردنەوە: لیستە نێردراو و نەنێردراوەکانی مانگێک
  final Future<MonthLists> Function(DateTime month, {int? days})? lists;

  @override
  State<StatsDashboardScreen> createState() => _StatsDashboardScreenState();
}

// ── ڕەنگەکان ──
Color get _deep => AppColors.brandDeep;
Color get _bg => AppColors.wash;
Color get _card => AppColors.surface;
Color get _line => AppColors.line;
Color get _ink => AppColors.ink;
Color get _muted => AppColors.muted;
Color get _gold => AppColors.gold;
Color get _amber => AppColors.warn;
Color get _workerC => AppColors.brand;
Color get _driverC => attBlue;

class _StatsDashboardScreenState extends State<StatsDashboardScreen> {
  static const _monthNames = [
    'کانوونی 2',
    'شوبات',
    'ئازار',
    'نیسان',
    'ئایار',
    'حوزەیران',
    'تەممووز',
    'ئاب',
    'ئەیلوول',
    'تشرینی 1',
    'تشرینی 2',
    'کانوونی 1',
  ];

  int _span = 6;
  List<MonthSummary>? _months;
  List<_Coverage> _cover = const [];
  List<DataQuality> get _quality => [for (final c in _cover) c.quality];
  int _hidden = 0; // مانگەکانی پێش دەستپێکردن
  int _sel = 0;
  int _trend = 0; // 0 ژمارە، 1 ئامادەبوون، 2 مووچە
  bool _error = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _exportPdf() async {
    final months = _months;
    if (months == null) return;
    setState(() => _exporting = true);
    try {
      final bytes = await DashboardPdf.build(months, months[_sel], monthName: _mName);
      final m = months[_sel].month;
      final saved = await exportFile(
        bytes,
        'amar_${m.year}_${m.month.toString().padLeft(2, '0')}.pdf',
        mime: 'application/pdf',
        subject: 'ڕاپۆرتی ئامار',
      );
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا: $saved');
    } catch (e) {
      debugPrint('⚠️ dashboard pdf: $e');
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// ڕۆژانی کاری مانگێک (هەینی ناژمێردرێت)؛ مانگی ئێستا تەنها تا ئەمڕۆ
  static int _workDays(DateTime m) {
    final now = DateTime.now();
    final last = DateTime(m.year, m.month + 1, 0);
    final end = last.isAfter(now) ? DateTime(now.year, now.month, now.day) : last;
    var n = 0;
    for (var d = DateTime(m.year, m.month, 1); !d.isAfter(end); d = DateTime(d.year, d.month, d.day + 1)) {
      if (d.weekday != DateTime.friday) n++;
    }
    return n;
  }

  /// ژمارەی دوایین بارکردن: وەڵامی کۆن (ماوەیەکی تر) کە درەنگ دێت پشتگوێ دەخرێت
  int _req = 0;

  Future<void> _load() async {
    final req = ++_req;
    setState(() {
      _error = false;
      _months = null;
    });
    final now = DateTime.now();
    final months = [for (var i = _span - 1; i >= 0; i--) DateTime(now.year, now.month - i)];
    try {
      final load = widget.loader ?? AttendanceService.payroll;
      final rowsF = Future.wait(months.map(load))..ignore(); // هەڵەکەی لە خوارەوە دەگیرێت
      var cover = [for (final _ in months) const _Coverage()];
      if (widget.loader == null || widget.coverage != null) {
        try {
          cover = await _coverage(months);
        } catch (e) {
          debugPrint('⚠️ coverage: $e'); // بێ ئەمە داشبۆرد هەر کار دەکات
        }
      }
      final rows = await rowsF;
      var list = [for (var i = 0; i < months.length; i++) MonthSummary(months[i], rows[i])];
      // مانگەکانی سەرەتا: بەتاڵ یان پێش دەستپێکردنی تۆمارکردنی ئامادەبوون
      var hidden = 0;
      while (list.length > 1 && (list.first.empty || cover.first.quality == DataQuality.none)) {
        list = list.sublist(1);
        cover = cover.sublist(1);
        hidden++;
      }
      if (!mounted || req != _req) return;
      setState(() {
        _months = list;
        _cover = cover;
        _hidden = hidden;
        // مانگی ئێستا هێشتا تەواو نەبووە: مانگی پێشوو هەڵدەبژێردرێت
        _sel = list.length > 1 && _isCurrent(list.last.month) ? list.length - 2 : list.length - 1;
      });
    } catch (e) {
      debugPrint('⚠️ dashboard: $e');
      if (mounted && req == _req) setState(() => _error = true);
    }
  }

  /// دۆخی ئامادەبوونی هەر مانگێک؛ ژمارەی لیستەکان تەنها بۆ مانگی کراوە دەپرسرێت
  Future<List<_Coverage>> _coverage(List<DateTime> months) async {
    final live = widget.loader == null;
    final closedFn = widget.closed ?? (live ? MonthLock.list : () async => const <ClosedMonth>[]);
    final listsFn = widget.lists ?? (live ? MonthLists.load : null);
    final (days, closed) = await (
      (widget.coverage ?? AttendanceService.attendanceCoverage)(
          months.first, DateTime(months.last.year, months.last.month + 1, 0)),
      closedFn(),
    ).wait;
    final done = {for (final c in closed) DateTime(c.month.year, c.month.month)};
    return Future.wait(months.map((m) async {
      final isClosed = done.contains(m), n = days[m] ?? 0;
      return _Coverage(
        known: true,
        closed: isClosed,
        days: n,
        workDays: _workDays(m),
        lists: isClosed || n == 0 ? null : await listsFn?.call(m, days: n),
      );
    }));
  }

  String _mName(DateTime m) => _monthNames[m.month - 1];
  String _mFull(DateTime m) => '${_mName(m)} ${m.year}';
  bool _isCurrent(DateTime m) {
    final n = DateTime.now();
    return m.year == n.year && m.month == n.month;
  }

  static String _num(num v, {int digits = 0}) {
    final s = v.toStringAsFixed(digits);
    final parts = s.split('.');
    final b = StringBuffer();
    final i = parts[0].replaceFirst('-', '');
    if (parts[0].startsWith('-')) b.write('-');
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

  /// مانگەکە هێشتا بەردەوامە: مووچەکەی تا ئەمڕۆیە
  bool _running(int i) => _isCurrent(_months![i].month) && !_cover[i].closed;

  /// مانگی پێشووی تەواو (بۆ بەراورد)؛ null ئەگەر ئەم مانگە یان هیچ مانگێکی پێشوو تەواو نەبێت.
  /// مانگی بەردەوام (چەند ڕۆژێک) لەگەڵ مانگێکی تەواو بەراورد ناکرێت.
  int? _prevComplete(int i) {
    if (_quality[i] != DataQuality.complete || _running(i)) return null;
    for (var k = i - 1; k >= 0; k--) {
      if (_quality[k] == DataQuality.complete && !_months![k].empty) return k;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final months = _months;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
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
                PopupMenuItem(value: 3, child: Text('3 مانگی کۆتایی')),
                PopupMenuItem(value: 6, child: Text('6 مانگی کۆتایی')),
                PopupMenuItem(value: 12, child: Text('12 مانگی کۆتایی')),
              ],
            ),
            IconButton(
              tooltip: 'ڕاپۆرتی PDF',
              onPressed: _months == null || _exporting ? null : _exportPdf,
              icon: _exporting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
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
    final q = _quality[_sel];
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 820;
        final side = c.maxWidth > 1200 ? (c.maxWidth - 1160) / 2 : (wide ? 22.0 : 12.0);

        final hero = _HeroCard(
          months: months,
          quality: _quality,
          selected: _sel,
          label: _mName,
          fullLabel: (x) => '${_mFull(x)}${_isCurrent(x) ? ' (تا ئێستا)' : ''}',
          prev: _prevComplete(_sel),
          running: _running(_sel),
          onSelect: (i) => setState(() => _sel = i),
        );
        final warn = q == DataQuality.complete
            ? null
            : _DataNotice(current: _isCurrent(m.month), cover: _cover[_sel]);
        final force = _WorkforceCard(month: m);
        final comp = _CompositionCard(month: m);
        final trend = _TrendCard(
          months: months,
          quality: _quality,
          label: _mName,
          selected: _sel,
          mode: _trend,
          onMode: (v) => setState(() => _trend = v),
          onSelect: (i) => setState(() => _sel = i),
        );
        final table = _TableCard(
          months: months,
          quality: _quality,
          label: _mFull,
          selected: _sel,
          onSelect: (i) => setState(() => _sel = i),
        );
        Widget pair(Widget a, Widget b) => wide
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: a),
                    const SizedBox(width: 14),
                    Expanded(child: b),
                  ],
                ),
              )
            : Column(children: [a, const SizedBox(height: 12), b]);

        return ListView(
          padding: EdgeInsets.fromLTRB(side, 14, side, 32),
          children: [
            hero,
            if (warn != null) ...[const SizedBox(height: 12), warn],
            const SizedBox(height: 22),
            _SectionTitle(
              '${_mFull(m.month)}${_isCurrent(m.month) ? ' — تا ئەمڕۆ' : ''}',
              'هێزی کار و پێکهاتەی مووچەی ئەو مانگەی هەڵتبژاردووە',
            ),
            pair(force, comp),
            const SizedBox(height: 22),
            const _SectionTitle('ڕەوتی مانگەکان', 'دەست لە ستوونی هەر مانگێک بدە بۆ هەڵبژاردنی'),
            trend,
            const SizedBox(height: 12),
            table,
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '«بەپێی ڕۆژی هاتن» = کۆی ڕۆژانی کاری هەمووان دابەش 30؛ ئەگەر کەسێک لە دوو شەفت بێت، هەر شەفتێک جیا دەژمێردرێت. '
                'ژمارەکان لە لیستی مووچەوەن. مانگی داخراو تەواوە؛ مانگێکی کراوە کە لیستی ئامادەبوونی زیاتر لە 5٪ ـی کارمەندانی نەنێردرابێت «ناتەواو»ـە و بەراورد ناکرێت.'
                '${_hidden > 0 ? ' $_hidden مانگی پێش دەستپێکردنی تۆمارکردن پیشان نادرێت.' : ''}',
                style: TextStyle(fontSize: AppText.sm, color: _muted, height: 1.6),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ═════════════════════════ بەشەکان ═════════════════════════

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, this.sub);
  final String title, sub;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(fontFamily: AppTheme.display, fontWeight: FontWeight.w900, fontSize: AppText.xl, color: _ink),
        ),
        const SizedBox(height: 2),
        Text(sub, style: TextStyle(fontSize: AppText.sm, color: _muted)),
      ],
    ),
  );
}

BoxDecoration _cardDeco() => BoxDecoration(
  color: _card,
  borderRadius: BorderRadius.circular(AppRadius.xl),
  border: Border.all(color: _line),
);

/// 🟢 سەرپەڕە: کۆی مووچە + هێڵی مانگەکان
class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.months,
    required this.quality,
    required this.selected,
    required this.label,
    required this.fullLabel,
    required this.prev,
    required this.running,
    required this.onSelect,
  });

  final List<MonthSummary> months;
  final List<DataQuality> quality;
  final int selected;
  final String Function(DateTime) label, fullLabel;
  final int? prev;
  final bool running;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final m = months[selected];
    final q = quality[selected];
    final p = prev == null ? null : months[prev!];
    final diff = p == null || p.salary == 0 ? null : m.salary - p.salary;
    final fmt = _StatsDashboardScreenState._num;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF06221A), _deep, AppColors.emblemMid],
        ),
        boxShadow: const [BoxShadow(color: Color(0x1F0B3326), blurRadius: 20, offset: Offset(0, 6))],
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: LayoutBuilder(
        builder: (context, c) {
          final info = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'کۆی مووچەی هەموو ستاف',
                      style: TextStyle(color: Color(0xCCFFFFFF), fontWeight: FontWeight.w700, fontSize: AppText.md),
                    ),
                  ),
                  _QualityPill(q, dark: true),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                fullLabel(m.month),
                style: TextStyle(
                  fontFamily: AppTheme.display,
                  color: _gold,
                  fontWeight: FontWeight.w800,
                  fontSize: AppText.lg,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      fmt(m.salary),
                      style: TextStyle(
                        fontFamily: AppTheme.display,
                        fontSize: 44,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.1,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'دینار',
                      style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700, color: Color(0xB3FFFFFF)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _HeroChip(Icons.groups_rounded, '${fmt(m.people)} کەس لە لیستی مووچە'),
                  if (diff != null && diff != 0)
                    _HeroChip(
                      diff > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                      '${fmt(diff.abs())} ${diff > 0 ? 'زیاتر' : 'کەمتر'} لە ${label(p!.month)}',
                    )
                  else if (q != DataQuality.complete && months.length > 1)
                    const _HeroChip(Icons.block_rounded, 'بەراورد ناکرێت', muted: true)
                  else if (running && months.length > 1)
                    const _HeroChip(Icons.hourglass_top_rounded, 'مانگەکە بەردەوامە', muted: true),
                ],
              ),
            ],
          );
          final strip = _MonthStrip(
            months: months,
            quality: quality,
            selected: selected,
            label: label,
            onSelect: onSelect,
          );
          if (c.maxWidth >= 760) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: info),
                const SizedBox(width: 28),
                SizedBox(width: (months.length * 84.0).clamp(220, 520).toDouble(), child: strip),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [info, const SizedBox(height: 16), strip],
          );
        },
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip(this.icon, this.text, {this.muted = false});
  final IconData icon;
  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .10), borderRadius: BorderRadius.circular(AppRadius.xl)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: muted ? Colors.white54 : _gold),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: muted ? Colors.white60 : Colors.white),
          ),
        ),
      ],
    ),
  );
}

/// هێڵی مانگەکان لە ناو سەرپەڕە: ستوونی بچووک بەپێی مووچە
class _MonthStrip extends StatelessWidget {
  const _MonthStrip({
    required this.months,
    required this.quality,
    required this.selected,
    required this.label,
    required this.onSelect,
  });

  final List<MonthSummary> months;
  final List<DataQuality> quality;
  final int selected;
  final String Function(DateTime) label;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final max = months.fold<num>(1, (a, x) => x.salary > a ? x.salary : a);
    return SizedBox(
      height: 92,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < months.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                label: label(months[i].month),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  onTap: () => onSelect(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                    decoration: BoxDecoration(
                      color: i == selected ? Colors.white.withValues(alpha: .12) : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              heightFactor: (months[i].salary / max).clamp(.04, 1).toDouble(),
                              widthFactor: .55,
                              child: _Bar(
                                color: i == selected ? _gold : Colors.white.withValues(alpha: .45),
                                partial: quality[i] != DataQuality.complete,
                                radius: 5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        // ناوی مانگ لە دەقی گەورەدا بچووک دەبێتەوە، نەک ببڕدرێت
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label(months[i].month),
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: AppText.xs,
                              fontWeight: i == selected ? FontWeight.w800 : FontWeight.w600,
                              color: i == selected ? Colors.white : Colors.white60,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// ستوونێک؛ ئەگەر داتاکە ناتەواو بێت: هێڵکاری + چوارچێوە
class _Bar extends StatelessWidget {
  const _Bar({required this.color, this.partial = false, this.radius = 6});
  final Color color;
  final bool partial;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.vertical(top: Radius.circular(radius));
    if (!partial) {
      return DecoratedBox(
        decoration: BoxDecoration(color: color, borderRadius: r),
      );
    }
    return ClipRRect(
      borderRadius: r,
      child: CustomPaint(
        painter: _HatchPainter(color),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: r,
            border: Border.all(color: color, width: 1.4),
          ),
        ),
      ),
    );
  }
}

class _HatchPainter extends CustomPainter {
  _HatchPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color.withValues(alpha: color.a * .55)
      ..strokeWidth = 1.4;
    for (double x = -size.height; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
  }

  @override
  bool shouldRepaint(_HatchPainter old) => old.color != color;
}

class _QualityPill extends StatelessWidget {
  const _QualityPill(this.q, {this.dark = false});
  final DataQuality q;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    if (q == DataQuality.complete) {
      return dark ? const SizedBox.shrink() : _Dot(AppColors.present, 'تەواو');
    }
    final text = q == DataQuality.partial ? 'داتای ناتەواو' : 'بێ ئامادەبوون';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: dark ? _gold.withValues(alpha: .18) : _amber.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.warning_amber_rounded, size: 14, color: dark ? _gold : _amber),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w800, color: dark ? _gold : _amber),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color, this.text);
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(
        text,
        style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: color),
      ),
    ],
  );
}

/// ⚠️ ڕوونکردنەوە: ئامادەبوونی ئەم مانگە تەواو تۆمار نەکراوە
class _DataNotice extends StatelessWidget {
  const _DataNotice({required this.current, required this.cover});
  final bool current;
  final _Coverage cover;

  @override
  Widget build(BuildContext context) {
    final fmt = _StatsDashboardScreenState._num;
    final lists = cover.lists;
    final head = cover.days == 0
        ? 'هیچ ئامادەبوونێک بۆ ئەم مانگە تۆمار نەکراوە'
        : lists != null && lists.missing > 0
        ? '${fmt(lists.missing)} لیست لە ${fmt(lists.expected)} لیستی ئامادەبوون${current ? 'ی تا ئەمڕۆ' : ''} نەنێردراون'
        : 'تەنها ${fmt(cover.days)} ڕۆژ لە ${fmt(cover.workDays)} ڕۆژی کار${current ? 'ی تا ئەمڕۆ' : ''} ئامادەبوونی تۆمار کراوە';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.soft(Color(0xFFFFF7E8)),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: const Color(0xFFF0D9A8)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_rounded, color: _amber, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  head,
                  style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(Color(0xFF6B4A0E)), height: 1.4),
                ),
                const SizedBox(height: 4),
                Text(
                  'بۆیە ئامادەبوون و مووچەی ئەم مانگە ڕاستەقینە نین و لەگەڵ مانگەکانی تر بەراورد ناکرێن. '
                  'کاتێک چاودێران هەموو ڕۆژێک لیستەکان بنێرن، ژمارەکان ڕاست دەبنەوە.',
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.fg(Color(0xFF7A5A1E)), height: 1.55),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 👷 هێزی کار: کرێکار و شۆفێر
class _WorkforceCard extends StatelessWidget {
  const _WorkforceCard({required this.month});
  final MonthSummary month;

  @override
  Widget build(BuildContext context) {
    final w = month.job('worker'), d = month.job('driver');
    final pay = w.salary + d.salary;
    final fmt = _StatsDashboardScreenState._num;
    final money = _StatsDashboardScreenState._money;
    return Container(
      decoration: _cardDeco(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'هێزی کار',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: _ink),
          ),
          const SizedBox(height: 12),
          _JobRow(label: 'کرێکار', icon: Icons.cleaning_services_rounded, color: _workerC, j: w),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: _line),
          ),
          _JobRow(label: 'شۆفێر', icon: Icons.local_shipping_rounded, color: _driverC, j: d),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _MiniStat('مووچەی کرێکار و شۆفێر', '${money(pay)} دینار')),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStat('تێکڕای مووچەی کرێکارێک', w.count == 0 ? '—' : '${fmt(w.salary / w.count)} دینار'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow({required this.label, required this.icon, required this.color, required this.j});
  final String label;
  final IconData icon;
  final Color color;
  final JobMonth j;

  @override
  Widget build(BuildContext context) {
    final fmt = _StatsDashboardScreenState._num;
    return Row(
      children: [
        _Ring(value: j.rate, color: color, size: 66),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 17, color: color),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: AppText.md),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: fmt(j.count),
                      style: TextStyle(
                        fontFamily: AppTheme.display,
                        fontSize: AppText.h2,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    TextSpan(
                      text: '  کەس لە لیست',
                      style: TextStyle(fontSize: AppText.sm, color: _muted),
                    ),
                  ],
                ),
              ),
              Text(
                '${fmt(j.equivalent, digits: 1)} کەس بەپێی ڕۆژی هاتن  •  ${fmt(j.days)} ڕۆژی کار',
                style: TextStyle(fontSize: AppText.sm, color: _muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// بازنەی ڕێژەی ئامادەبوون
class _Ring extends StatelessWidget {
  const _Ring({required this.value, required this.color, this.size = 64});
  final double? value;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        SizedBox.expand(
          child: CircularProgressIndicator(
            value: value ?? 0,
            strokeWidth: 7,
            strokeCap: StrokeCap.round,
            backgroundColor: color.withValues(alpha: .12),
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
        Text(
          _StatsDashboardScreenState._pct(value),
          style: TextStyle(fontFamily: AppTheme.display, fontWeight: FontWeight.w800, fontSize: AppText.lg, color: color),
        ),
      ],
    ),
  );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: AppText.xs, color: _muted),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: _ink),
          ),
        ),
      ],
    ),
  );
}

/// 💰 پێکهاتەی مووچە بەپێی پیشە: ستوونی ئاسۆیی ١٠٠٪ + لیست
class _CompositionCard extends StatelessWidget {
  const _CompositionCard({required this.month});
  final MonthSummary month;

  @override
  Widget build(BuildContext context) {
    final total = month.salary == 0 ? 1 : month.salary;
    final parts = [
      for (final (key, name, color) in dashJobs)
        if (month.job(key).count > 0) (name, color, month.job(key)),
    ];
    final fmt = _StatsDashboardScreenState._num;
    final money = _StatsDashboardScreenState._money;
    return Container(
      decoration: _cardDeco(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'مووچە بەپێی پیشە',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: _ink),
          ),
          const SizedBox(height: 2),
          Text('بەشی هەر پیشەیەک لە کۆی مووچە', style: TextStyle(fontSize: AppText.sm, color: _muted)),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: SizedBox(
              height: 18,
              child: Row(
                children: [
                  for (final (_, color, j) in parts)
                    if (j.salary > 0)
                      Expanded(
                        flex: (j.salary / total * 1000).round().clamp(1, 1000),
                        child: Container(color: color, margin: const EdgeInsetsDirectional.only(end: 2)),
                      ),
                  if (parts.every((p) => p.$3.salary <= 0)) Expanded(child: ColoredBox(color: _line)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (final (name, color, j) in parts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: name,
                            style: TextStyle(fontWeight: FontWeight.w800, color: _ink),
                          ),
                          TextSpan(
                            text: '  ${fmt(j.count)} کەس',
                            style: TextStyle(fontSize: AppText.sm, color: _muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Text(
                    money(j.salary),
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  SizedBox(
                    width: 46,
                    child: Text(
                      '${(j.salary / total * 100).round()}٪',
                      textAlign: TextAlign.end,
                      style: TextStyle(fontSize: AppText.sm, color: _muted),
                    ),
                  ),
                ],
              ),
            ),
          if (parts.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'هیچ کەسێک لە لیستی مووچەی ئەم مانگەدا نییە',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted),
              ),
            ),
        ],
      ),
    );
  }
}

/// 📈 ڕەوتی مانگەکان: یەک کارت، سێ بینین
class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.months,
    required this.quality,
    required this.label,
    required this.selected,
    required this.mode,
    required this.onMode,
    required this.onSelect,
  });

  final List<MonthSummary> months;
  final List<DataQuality> quality;
  final String Function(DateTime) label;
  final int selected, mode;
  final ValueChanged<int> onMode, onSelect;

  @override
  Widget build(BuildContext context) {
    final fmt = _StatsDashboardScreenState._num;
    final money = _StatsDashboardScreenState._money;
    final pct = _StatsDashboardScreenState._pct;
    // هەر مانگێک: لیستی (بەها، ڕەنگ)، و نووسینی سەرەوە
    late final List<(String, Color)> legend;
    late final List<List<(double, Color)>> values;
    late final List<String> tops;
    late final String note;
    switch (mode) {
      case 1:
        legend = [('کرێکار', _workerC), ('شۆفێر', _driverC)];
        values = [
          for (final m in months) [(m.job('worker').rate ?? 0, _workerC), (m.job('driver').rate ?? 0, _driverC)],
        ];
        tops = [for (final m in months) pct(m.job('worker').rate)];
        note = 'ڕێژەی ئامادەبوون: ژمارە بەپێی ڕۆژی هاتن دابەش ژمارەی کەس';
      case 2:
        legend = [for (final (_, n, c) in dashJobs) (n, c)];
        values = [
          for (final m in months) [for (final (k, _, c) in dashJobs) (m.job(k).salary.toDouble(), c)],
        ];
        tops = [for (final m in months) m.empty ? '—' : money(m.salary)];
        note = 'کۆی مووچە، بەشی هەر پیشەیەک بە ڕەنگێک';
      default:
        legend = [('لە لیست', Color(0xFFB9D9C6)), ('بەپێی ڕۆژی هاتن', _workerC)];
        values = [
          for (final m in months)
            [(m.job('worker').count.toDouble(), const Color(0xFFB9D9C6)), (m.job('worker').equivalent, _workerC)],
        ];
        tops = [for (final m in months) fmt(m.job('worker').equivalent, digits: 0)];
        note = 'ژمارەی کرێکار: لە لیست، و بەپێی ڕۆژی هاتن';
    }
    final stacked = mode == 2;
    final max = mode == 1
        ? 1.0
        : values.fold<double>(1, (a, v) {
            final t = stacked
                ? v.fold<double>(0, (s, x) => s + x.$1)
                : v.fold<double>(0, (s, x) => x.$1 > s ? x.$1 : s);
            return t > a ? t : a;
          });

    return Container(
      decoration: _cardDeco(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              backgroundColor: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.selected) ? _deep : Colors.transparent,
              ),
              foregroundColor: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.selected) ? Colors.white : _ink,
              ),
              side: WidgetStatePropertyAll(BorderSide(color: _line)),
            ),
            segments: const [
              ButtonSegment(value: 0, label: Text('ژمارە')),
              ButtonSegment(value: 1, label: Text('ئامادەبوون')),
              ButtonSegment(value: 2, label: Text('مووچە')),
            ],
            selected: {mode},
            onSelectionChanged: (s) => onMode(s.first),
          ),
          const SizedBox(height: 12),
          Text(note, style: TextStyle(fontSize: AppText.sm, color: _muted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final (n, c) in legend)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
                    ),
                    const SizedBox(width: 5),
                    Text(n, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700)),
                  ],
                ),
              if (quality.any((q) => q != DataQuality.complete))
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(width: 12, height: 12, child: _Bar(color: _muted, partial: true, radius: 2)),
                    const SizedBox(width: 5),
                    Text(
                      'داتای ناتەواو',
                      style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: _muted),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 210,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: months.length * 130.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < months.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onSelect(i),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                            decoration: BoxDecoration(
                              color: i == selected ? AppColors.wash : Colors.transparent,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  tops[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.fade,
                                  softWrap: false,
                                  style: TextStyle(
                                    fontSize: AppText.xs,
                                    fontWeight: FontWeight.w800,
                                    color: quality[i] == DataQuality.complete ? _ink : _muted,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Expanded(
                                  child: stacked
                                      ? _StackBar(
                                          parts: values[i],
                                          max: max,
                                          partial: quality[i] != DataQuality.complete,
                                        )
                                      : Row(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            for (final (v, c) in values[i])
                                              Expanded(
                                                child: Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                                                  child: FractionallySizedBox(
                                                    alignment: Alignment.bottomCenter,
                                                    heightFactor: (v / max).clamp(.015, 1).toDouble(),
                                                    child: _Bar(color: c, partial: quality[i] != DataQuality.complete),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                ),
                                const SizedBox(height: 6),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    label(months[i].month),
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      fontSize: AppText.xs,
                                      fontWeight: i == selected ? FontWeight.w800 : FontWeight.w600,
                                      color: i == selected ? AppColors.deepText : _muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StackBar extends StatelessWidget {
  const _StackBar({required this.parts, required this.max, required this.partial});
  final List<(double, Color)> parts;
  final double max;
  final bool partial;

  @override
  Widget build(BuildContext context) {
    final total = parts.fold<double>(0, (s, x) => s + x.$1);
    if (total <= 0) return const SizedBox.shrink();
    return FractionallySizedBox(
      alignment: Alignment.bottomCenter,
      heightFactor: (total / max).clamp(.015, 1).toDouble(),
      widthFactor: .7,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (v, c) in parts.reversed)
              if (v > 0)
                Expanded(
                  flex: (v / total * 1000).round().clamp(1, 1000),
                  child: _Bar(color: c, partial: partial, radius: 0),
                ),
          ],
        ),
      ),
    );
  }
}

/// 📋 خشتەی مانگەکان
class _TableCard extends StatelessWidget {
  const _TableCard({
    required this.months,
    required this.quality,
    required this.label,
    required this.selected,
    required this.onSelect,
  });

  final List<MonthSummary> months;
  final List<DataQuality> quality;
  final String Function(DateTime) label;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final fmt = _StatsDashboardScreenState._num;
    final pct = _StatsDashboardScreenState._pct;
    final head = TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: _muted);
    const cell = TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]);
    return Container(
      decoration: _cardDeco(),
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(8, 0, 8, 10),
            child: Text(
              'خشتەی مانگەکان',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: _ink),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                Expanded(flex: 5, child: Text('مانگ', style: head)),
                Expanded(
                  flex: 3,
                  child: Text('کرێکار', style: head, textAlign: TextAlign.center),
                ),
                Expanded(
                  flex: 3,
                  child: Text('ئامادەبوون', style: head, textAlign: TextAlign.center),
                ),
                Expanded(
                  flex: 5,
                  child: Text('کۆی مووچە', style: head, textAlign: TextAlign.end),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: _line),
          for (var i = months.length - 1; i >= 0; i--)
            InkWell(
              onTap: () => onSelect(i),
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
                decoration: BoxDecoration(
                  color: i == selected ? AppColors.wash : null,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: quality[i] == DataQuality.complete ? AppColors.present : _amber,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              label(months[i].month),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: cell.copyWith(fontWeight: i == selected ? FontWeight.w900 : FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(fmt(months[i].job('worker').count), style: cell, textAlign: TextAlign.center),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        quality[i] == DataQuality.complete ? pct(months[i].job('worker').rate) : '—',
                        style: cell.copyWith(color: _workerC),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Text(months[i].empty ? '—' : fmt(months[i].salary), style: cell, textAlign: TextAlign.end),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: Wrap(
              spacing: 14,
              children: [_Dot(AppColors.present, 'ئامادەبوونی تەواو'), _Dot(_amber, 'ناتەواو')],
            ),
          ),
        ],
      ),
    );
  }
}
