// lib/screens/store/store_report_screen.dart
//
// 📊 ڕاپۆرتی مەخزەن: هەفتە / مانگ / ساڵ
//   • کورتە: بەهای دراوە، گاز، کەرەستە، بەراورد لەگەڵ ماوەی پێشوو
//   • چارتی ڕەوتی دان (ڕۆژ بە ڕۆژ، هەفتە بە هەفتە یان مانگ بە مانگ)
//   • کەرەستەکان: چەندی دراوە، گەڕاوەتەوە و هاتووە
//   • کرێکاران (کێ چی بردووە)، ئۆتۆمبێل، شۆفێران و وەرشە — ڕیزکراو
//   • Excel ـی هەمان ڕاپۆرت
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/file_export.dart';
import '../../services/store_lot_service.dart' show LotApi, StoreLot;
import '../../services/store_report.dart';
import '../../services/store_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../../services/store_ledger.dart';
import '../reports/fuel_report_screen.dart';
import '../workshop/workshop_screen.dart' show WorkshopReportScreen;
import 'store_screen.dart' show StoreHistoryPage, storeItemIcon;

Color get _deep => AppColors.brandDeep;
Color get _bg => AppColors.wash;
Color get _line => AppColors.line;
Color get _muted => AppColors.muted;
Color get _gold => AppColors.gold;
Color get _fuelC => AppColors.fuel;

/// ڕەنگی هەر کەرەستەیەک لە چارت و لیستەکاندا
List<Color> get _palette => [
  AppColors.brand, Color(0xFFD9A03A), Color(0xFF2D6BCF), Color(0xFFD2483C), //
  Color(0xFF7A55C7), Color(0xFF1F9AA6), Color(0xFFE0651C), Color(0xFF6C8A2E),
];

enum _List { workers, supervisors, teams, vehicles, drivers, workshop }

class StoreReportScreen extends StatefulWidget {
  const StoreReportScreen({super.key, this.initial});

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<StoreReport> Function(ReportRange r)? loader;

  /// کەرەستەی دراو بە چاودێران بۆ دابەشکردن (لۆتەکان)
  @visibleForTesting
  static Future<List<StoreLot>> Function()? lotsLoader;

  final ReportSpan? initial;

  @override
  State<StoreReportScreen> createState() => _StoreReportScreenState();
}

class _StoreReportScreenState extends State<StoreReportScreen> {
  late ReportRange _range = ReportRange.of(widget.initial ?? ReportSpan.month, DateTime.now());
  StoreReport? _r;
  List<StoreLot> _lots = const [];
  Object? _error;
  int _seq = 0;

  /// کەرەستەی هەڵبژێردراو (null = هەموو)
  int? _item;
  _List _list = _List.workers;
  String _q = '';
  DateTime? _picked;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _error = null;
      _picked = null;
    });
    try {
      final r = await (StoreReportScreen.loader ?? StoreReportService.load)(_range);
      List<StoreLot> lots;
      try {
        lots = await (StoreReportScreen.lotsLoader ?? () => LotApi.list(days: 365))();
      } catch (e) {
        debugPrint('⚠️ store report lots: $e');
        lots = const [];
      }
      if (!mounted || seq != _seq) return;
      setState(() {
        _r = r;
        _lots = lots;
        if (_item != null && !r.items.any((i) => i.id == _item)) _item = null;
      });
    } catch (e) {
      debugPrint('⚠️ store report: $e');
      if (mounted && seq == _seq) setState(() => _error = e);
    }
  }

  void _go(ReportRange r) {
    setState(() {
      _range = r;
      _r = null;
    });
    _load();
  }

  bool _ledgerBusy = false;

  Future<void> _ledger() async {
    setState(() => _ledgerBusy = true);
    try {
      final l = await StoreLedger.load(_range.from, _range.to);
      await StoreLedgerPdf.share(l);
      if (mounted) {
        attSnack(
          context,
          l.allOk ? 'PDF ئامادەیە • هاتن و دان ڕێکن' : 'PDF ئامادەیە • ${l.items.where((i) => !i.ok).length} کاڵا جیاوازی هەیە',
          ok: l.allOk,
        );
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _ledgerBusy = false);
    }
  }

  Future<void> _excel() async {
    final r = _r;
    if (r == null) return;
    try {
      final f = ReportRange.iso(_range.from);
      await exportFile(StoreReportService.excel(r, _range.label), 'ڕاپۆرتی-مەخزەن-$f.xlsx', subject: 'ڕاپۆرتی مەخزەن');
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'Excel دروست نەکرا'), ok: false);
    }
  }

  Color _colorOf(int itemId) {
    final r = _r;
    if (r == null) return _palette.first;
    final i = r.items.indexWhere((x) => x.id == itemId);
    return _palette[(i < 0 ? 0 : i) % _palette.length];
  }

  RItem? get _sel => _item == null ? null : _r?.items.where((i) => i.id == _item).firstOrNull;

  // ───────────────────────── build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _deep,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ڕاپۆرتی مەخزەن', style: TextStyle(fontWeight: FontWeight.w900)),
              Text(
                'کێ چی بردووە، کەی، و بە چەند',
                style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: AppText.sm),
              ),
            ],
          ),
          actions: [
            IconButton(
              key: const Key('report-excel'),
              tooltip: 'Excel',
              onPressed: _r == null ? null : _excel,
              icon: const Icon(Icons.table_view_rounded),
            ),
            IconButton(
              key: const Key('report-ledger'),
              tooltip: 'PDFی هاتن و دان + بەراورد',
              onPressed: _ledgerBusy ? null : _ledger,
              icon: _ledgerBusy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.picture_as_pdf_rounded),
            ),
            PopupMenuButton<int>(
              key: const Key('report-more'),
              tooltip: 'ڕاپۆرتی تر',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (v) => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => v == 0 ? FuelReportScreen(initial: _range) : WorkshopReportScreen(initial: _range),
              )),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 0, child: ListTile(leading: Icon(Icons.local_gas_station_rounded), title: Text('ڕاپۆرتی گاز'))),
                PopupMenuItem(value: 1, child: ListTile(leading: Icon(Icons.build_rounded), title: Text('ڕاپۆرتی وەرشە'))),
              ],
            ),
            IconButton(tooltip: 'نوێکردنەوە', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: Column(
          children: [
            _periodBar(),
            Expanded(child: _body(wide)),
          ],
        ),
      ),
    );
  }

  Widget _periodBar() {
    final nextFrom = _range.shift(1).from;
    final canNext = !nextFrom.isAfter(DateTime.now());
    return Container(
      color: _deep,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Row(
              children: [
                for (final (s, t) in const [
                  (ReportSpan.week, 'هەفتە'),
                  (ReportSpan.month, 'مانگ'),
                  (ReportSpan.year, 'ساڵ'),
                ])
                  Expanded(
                    child: GestureDetector(
                      key: Key('span-${s.name}'),
                      onTap: s == _range.span ? null : () => _go(ReportRange.of(s, _anchor())),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: s == _range.span ? _gold : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Text(
                          t,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: s == _range.span ? AppColors.deepText : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _navBtn(Icons.chevron_left_rounded, 'پێشوو', () => _go(_range.shift(-1)), const Key('period-prev')),
              Expanded(
                child: Text(
                  _range.label,
                  key: const Key('period-label'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w900),
                ),
              ),
              _navBtn(Icons.chevron_right_rounded, 'دواتر', canNext ? () => _go(_range.shift(1)) : null, const Key('period-next')),
            ],
          ),
        ],
      ),
    );
  }

  /// کاتێک جۆری ماوە دەگۆڕدرێت، هەمان شوێنی ئێستا دەمێنێت (نەک ئەمڕۆ)
  DateTime _anchor() {
    final now = DateTime.now();
    if (_range.contains(now)) return now;
    return _range.to;
  }

  Widget _navBtn(IconData i, String tip, VoidCallback? on, Key key) => Material(
    color: Colors.white.withValues(alpha: on == null ? .04 : .1),
    shape: const CircleBorder(),
    child: IconButton(
      key: key,
      tooltip: tip,
      onPressed: on,
      icon: Icon(i, color: on == null ? Colors.white24 : Colors.white),
    ),
  );

  Widget _body(bool wide) {
    if (_error != null && _r == null) return attErrorView(friendlyError(_error!, 'نەتوانرا بار بکرێت'), _load);
    final r = _r;
    if (r == null) return const Center(child: CircularProgressIndicator());

    final left = <Widget>[
      _hero(r),
      const SizedBox(height: 12),
      _itemChips(r),
      const SizedBox(height: 12),
      _chart(r),
      const SizedBox(height: 12),
      _itemsCard(r),
      const SizedBox(height: 12),
      ReceiptsCard(key: ValueKey('receipts-${_range.from}-${_range.to}'), from: _range.from, to: _range.to),
    ];
    final right = <Widget>[_lists(r)];

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(8, 14, 16, 24), children: left),
            ),
          ),
          Expanded(
            flex: 4,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 8, 24), children: right),
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
        children: [...left, const SizedBox(height: 12), ...right],
      ),
    );
  }

  // ───────────────────────── کورتە ─────────────────────────

  Widget _hero(StoreReport r) {
    final priced = r.value > 0;
    final main = priced ? r.value : r.itemsQty;
    final prev = priced ? r.prevValue : r.prevItems;
    final String delta;
    final Color dColor;
    IconData? dIcon;
    if (prev <= 0) {
      delta = main > 0 ? 'نوێ: ${_range.prevLabel} هیچ نەبوو' : 'هیچ شتێک نەدراوە';
      dColor = Colors.white60;
    } else {
      final p = ((main - prev) / prev * 100).round();
      delta = p == 0 ? 'وەک ${_range.prevLabel}' : '${p.abs()}٪ ${p > 0 ? 'زیاتر' : 'کەمتر'} لە ${_range.prevLabel}';
      dColor = p > 0 ? const Color(0xFFFFC98B) : const Color(0xFF9FE3B9);
      if (p != 0) dIcon = p > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded;
    }
    return Container(
      key: const Key('report-hero'),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF0E3D2D), Color(0xFF1B5A41)],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppColors.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            priced ? 'بەهای ئەو کەرەستە و گازەی دراوە' : 'ژمارەی ئەو کەرەستانەی دراون',
            style: TextStyle(color: Colors.white.withValues(alpha: .72), fontSize: AppText.md),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    storeQty(main),
                    key: const Key('report-total'),
                    style: TextStyle(
                      fontFamily: AppTheme.display,
                      color: Colors.white,
                      fontSize: 38,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(priced ? 'دینار' : 'دانە', style: TextStyle(color: _gold, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (dIcon != null) ...[Icon(dIcon, color: dColor, size: 18), const SizedBox(width: 5)],
              Flexible(
                child: Text(
                  delta,
                  key: const Key('report-delta'),
                  style: TextStyle(color: dColor, fontSize: AppText.sm, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _mini(Icons.inventory_2_rounded, storeQty(r.itemsQty), 'کەرەستە'),
              _mini(Icons.local_gas_station_rounded, storeQty(r.fuel), 'لیتر گاز'),
              _mini(Icons.groups_rounded, '${r.people}', 'کارمەند'),
              _mini(Icons.local_shipping_rounded, '${r.vehicleCount}', 'ئۆتۆمبێل'),
            ],
          ),
          if (!priced && r.moves > 0) ...[
            const SizedBox(height: 10),
            Text(
              'بۆ بینینی بەها بە دینار، لە کاتی «هاتن» نرخەکە بنووسە.',
              style: TextStyle(color: Colors.white.withValues(alpha: .6), fontSize: AppText.xs),
            ),
          ],
        ],
      ),
    );
  }

  Widget _mini(IconData i, String v, String l) => Expanded(
    child: Container(
      margin: const EdgeInsetsDirectional.only(end: 6),
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        children: [
          Icon(i, color: _gold, size: 18),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(v, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg)),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(l, style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: AppText.xs)),
          ),
        ],
      ),
    ),
  );

  // ───────────────────────── فلتەری کەرەستە ─────────────────────────

  Widget _itemChips(StoreReport r) {
    final list = [...r.items]..sort((a, b) => (b.given > 0 ? 1 : 0).compareTo(a.given > 0 ? 1 : 0));
    Widget chip(int? id, String label, Color c, IconData? icon) {
      final on = _item == id;
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: ChoiceChip(
          key: Key('item-chip-${id ?? 'all'}'),
          selected: on,
          showCheckmark: false,
          avatar: icon == null ? null : Icon(icon, size: 17, color: on ? Colors.white : c),
          label: Text(label),
          labelStyle: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.ink),
          selectedColor: c,
          backgroundColor: AppColors.surface,
          side: BorderSide(color: on ? c : _line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
          onSelected: (_) => setState(() {
            _item = id;
            _picked = null;
          }),
        ),
      );
    }

    final chips = [
      chip(null, 'هەموو کەرەستەکان', _deep, Icons.all_inclusive_rounded),
      for (final i in list) chip(i.id, i.name, _colorOf(i.id), storeItemIcon(i.name, fuel: i.fuel)),
    ];
    // شاشەی پان: هەمووی دیارە (چەند ڕیز)؛ مۆبایل: ڕاکێشان بە لادا
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 600
          ? Wrap(runSpacing: 8, children: chips)
          : SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: chips)),
    );
  }

  // ───────────────────────── چارت ─────────────────────────

  Widget _chart(StoreReport r) {
    final sel = _sel;
    final priced = sel == null && r.value > 0;
    final buckets = r.buckets;
    bool same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

    // بۆ هەر خانەیەک: [(کەرەستە، بڕ)]
    final stacks = <List<(int, num)>>[];
    for (final b in buckets) {
      final pts = r.series.where((p) => same(p.b, b));
      final parts = <(int, num)>[];
      for (final p in pts) {
        if (sel != null) {
          if (p.item == sel.id) parts.add((p.item, p.qty));
        } else if (priced) {
          parts.add((p.item, p.value));
        } else {
          final it = r.items.where((i) => i.id == p.item).firstOrNull;
          if (it != null && !it.fuel) parts.add((p.item, p.qty)); // گاز بە لیترە، تێکەڵ ناکرێت
        }
      }
      stacks.add(parts);
    }
    final totals = [for (final s in stacks) s.fold<num>(0, (a, x) => a + x.$2)];
    final maxV = totals.fold<num>(0, math.max);
    final unit = sel != null ? sel.unit : (priced ? 'دینار' : 'دانە');
    final step = buckets.length <= 12 ? 1 : (buckets.length / 8).ceil();
    final pickedI = _picked == null ? -1 : buckets.indexWhere((b) => same(b, _picked!));
    final title = switch (r.bucket) {
      'month' => 'مانگ بە مانگ',
      'week' => 'هەفتە بە هەفتە',
      _ => 'ڕۆژ بە ڕۆژ',
    };
    final head = pickedI >= 0
        ? '${_bucketLong(r, buckets[pickedI])}: ${storeQty(totals[pickedI])} $unit'
        : 'زۆرترین: ${storeQty(maxV)} $unit';

    return _card(
      key: const Key('report-chart'),
      title: 'ڕەوتی دان • $title',
      trailing: Text(sel?.name ?? (priced ? 'بە دینار' : 'بە دانە'), style: TextStyle(color: _muted, fontSize: AppText.sm)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(head, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
          const SizedBox(height: 10),
          if (maxV <= 0)
            Container(
              height: 150,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: Text('لەم ماوەیەدا هیچ شتێک نەدراوە', style: TextStyle(color: _muted)),
            )
          else
            SizedBox(
              height: 170,
              child: Directionality(
                textDirection: TextDirection.ltr, // کات لە چەپەوە بۆ ڕاست
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < buckets.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _picked = pickedI == i ? null : buckets[i]),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    heightFactor: totals[i] <= 0 ? 0.015 : math.max(.03, totals[i] / maxV).toDouble(),
                                    widthFactor: buckets.length > 20 ? .7 : .58,
                                    child: ClipRRect(
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                      child: Opacity(
                                        opacity: pickedI < 0 || pickedI == i ? 1 : .35,
                                        child: totals[i] <= 0
                                            ? Container(color: _line)
                                            : Column(
                                                children: [
                                                  for (final p in stacks[i].reversed)
                                                    if (p.$2 > 0)
                                                      Expanded(
                                                        flex: math.max(1, (p.$2 / totals[i] * 1000).round()),
                                                        child: Container(color: _colorOf(p.$1)),
                                                      ),
                                                ],
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 16,
                                child: i % step == 0
                                    ? FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          r.bucketLabel(buckets[i]),
                                          style: TextStyle(
                                            fontSize: AppText.xs,
                                            color: pickedI == i ? AppColors.ink : _muted,
                                            fontWeight: pickedI == i ? FontWeight.w800 : FontWeight.w500,
                                          ),
                                        ),
                                      )
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (sel == null && maxV > 0) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                for (final it in r.items)
                  if ((priced ? it.value : (it.fuel ? 0 : it.given)) > 0)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: _colorOf(it.id), borderRadius: BorderRadius.circular(3)),
                        ),
                        const SizedBox(width: 5),
                        Text(it.name, style: TextStyle(fontSize: AppText.sm, color: _muted)),
                      ],
                    ),
              ],
            ),
          ],
          if (pickedI < 0 && maxV > 0) ...[
            const SizedBox(height: 8),
            Text('دەست لە ستوونێک بدە بۆ بینینی ژمارەکەی', style: TextStyle(fontSize: AppText.xs, color: _muted)),
          ],
        ],
      ),
    );
  }

  String _bucketLong(StoreReport r, DateTime b) => switch (r.bucket) {
    'month' => '${kuMonths[b.month - 1]} ${b.year}',
    'week' => 'هەفتەی ${b.day}/${b.month}',
    _ => '${b.day}/${b.month}/${b.year}',
  };

  // ───────────────────────── کەرەستەکان ─────────────────────────

  /// ئەوەی ئێستا لای چاودێرە بۆ دابەشکردن (هێشتا نەدراوە بە کرێکار)، بۆ هەر کاڵایەک
  Map<int, ({num qty, int holders})> get _heldByItem {
    final end = _range.to.add(const Duration(days: 1));
    final qty = <int, num>{};
    final who = <int, Set<int>>{};
    for (final l in _lots) {
      if (!l.open || l.remaining <= 0) continue;
      final inRange = l.at != null && !l.at!.isBefore(_range.from) && l.at!.isBefore(end);
      final now = DateTime.now();
      final current = !end.isBefore(DateTime(now.year, now.month, now.day));
      if (!inRange && !current) continue;
      qty[l.itemId] = (qty[l.itemId] ?? 0) + l.remaining;
      (who[l.itemId] ??= {}).add(l.holder);
    }
    return {for (final e in qty.entries) e.key: (qty: e.value, holders: who[e.key]!.length)};
  }

  Widget _itemsCard(StoreReport r) {
    final held = _heldByItem;
    num out(RItem i) => i.given + (held[i.id]?.qty ?? 0);
    final list = r.items.where((i) => out(i) > 0 || i.received > 0 || i.returned > 0).toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : out(b).compareTo(out(a));
      });
    final maxGiven = r.items.fold<num>(0, (a, i) => math.max(a, i.fuel ? 0 : out(i)));
    return _card(
      key: const Key('report-items'),
      title: 'کەرەستەکان',
      trailing: Text('${list.length} جۆر', style: TextStyle(color: _muted, fontSize: AppText.sm)),
      child: list.isEmpty
          ? const _Empty('لەم ماوەیەدا هیچ جوڵەیەک نییە')
          : Column(
              children: [
                for (final i in list)
                  InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    onTap: () => setState(() => _item = _item == i.id ? null : i.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: _colorOf(i.id).withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            child: Icon(storeItemIcon(i.name, fuel: i.fuel), color: _colorOf(i.id), size: 21),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        i.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg),
                                      ),
                                    ),
                                    Text(
                                      '${storeQty(out(i))} ${i.unit}',
                                      style: TextStyle(fontWeight: FontWeight.w900, color: _colorOf(i.id)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    minHeight: 6,
                                    value: i.fuel || maxGiven <= 0 ? (out(i) > 0 ? 1 : 0) : (out(i) / maxGiven).toDouble(),
                                    backgroundColor: AppColors.wash,
                                    color: _colorOf(i.id),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  [
                                    if (i.people > 0) '${i.people} کەس',
                                    if (held[i.id] case final h?) 'لای ${h.holders} چاودێر بۆ دابەشکردن: ${storeQty(h.qty)}',
                                    if (i.vehicles > 0) '${i.vehicles} ئۆتۆمبێل',
                                    if (i.replaced > 0) 'لە جیاتی شکاو/ون: ${storeQty(i.replaced)}',
                                    if (i.returned > 0) 'گەڕاوە: ${storeQty(i.returned)}',
                                    if (i.received > 0) 'هات: ${storeQty(i.received)}',
                                    if (i.value > 0) '${storeQty(i.value)} د.',
                                    'ماوە: ${storeQty(i.onHand)}',
                                  ].join('  •  '),
                                  style: TextStyle(color: _muted, fontSize: AppText.xs),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  // ───────────────────────── لیستەکان ─────────────────────────

  Widget _lists(StoreReport r) {
    final sel = _sel;
    final tabs = [
      (_List.workers, 'کرێکاران', Icons.person_rounded, r.workers.length),
      (_List.supervisors, 'چاودێران', Icons.supervisor_account_rounded, {for (final l in _lotsIn) l.holder}.length),
      (_List.teams, 'تیمەکان', Icons.groups_rounded, {for (final w in r.workers) w.team}.length),
      (_List.vehicles, 'ئۆتۆمبێل', Icons.local_shipping_rounded, r.vehicles.length),
      (_List.drivers, 'شۆفێران', Icons.badge_rounded, r.drivers.length),
      (_List.workshop, 'وەرشە', Icons.build_rounded, r.workshop.length),
    ];
    return _card(
      key: const Key('report-lists'),
      title: 'کێ چی بردووە',
      trailing: sel == null
          ? null
          : Text('تەنها: ${sel.name}', style: TextStyle(color: _colorOf(sel.id), fontWeight: FontWeight.w800, fontSize: AppText.sm)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (k, t, ic, n) in tabs)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      key: Key('list-${k.name}'),
                      selected: _list == k,
                      showCheckmark: false,
                      avatar: Icon(ic, size: 17, color: _list == k ? _gold : _muted),
                      label: Text('$t ($n)'),
                      labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _list == k ? Colors.white : AppColors.ink),
                      selectedColor: _deep,
                      backgroundColor: AppColors.wash,
                      side: BorderSide(color: _list == k ? _deep : _line),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                      onSelected: (_) => setState(() => _list = k),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          switch (_list) {
            _List.workers => _workers(r),
            _List.supervisors => _supervisors(),
            _List.teams => _teamsList(r),
            _List.vehicles => _vehicles(r),
            _List.drivers => _drivers(r),
            _List.workshop => _workshop(r),
          },
        ],
      ),
    );
  }

  /// ئەو لۆتانەی لەم ماوەیەدا دراون، یان هێشتا شتیان لای چاودێر ماوە
  List<StoreLot> get _lotsIn {
    final end = _range.to.add(const Duration(days: 1));
    return [
      for (final l in _lots)
        if ((_item == null || l.itemId == _item) &&
            ((l.at != null && !l.at!.isBefore(_range.from) && l.at!.isBefore(end)) || (l.open && l.remaining > 0)))
          l,
    ];
  }

  Widget _supervisors() {
    final by = <int, List<StoreLot>>{};
    for (final l in _lotsIn) {
      if (_q.isEmpty || l.holderName.contains(_q)) by.putIfAbsent(l.holder, () => []).add(l);
    }
    final rows = by.values.toList()
      ..sort((a, b) => b.fold<int>(0, (s, l) => s + l.taken).compareTo(a.fold<int>(0, (s, l) => s + l.taken)));
    final top = rows.fold<int>(0, (m, g) => math.max(m, g.fold<int>(0, (s, l) => s + l.taken)));
    return Column(
      children: [
        if (by.length > 6) _search(),
        if (rows.isEmpty)
          const _Empty('هیچ کەرەستەیەک بۆ دابەشکردن نەدراوە بە چاودێران')
        else
          for (var i = 0; i < rows.length; i++)
            () {
              final g = rows[i];
              final taken = g.fold<int>(0, (s, l) => s + l.taken);
              final given = g.fold<int>(0, (s, l) => s + l.given);
              final left = g.fold<int>(0, (s, l) => s + (l.open ? l.remaining : 0));
              final back = g.fold<int>(0, (s, l) => s + (l.returned ?? l.back));
              return _Rank(
                key: Key('supervisor-${g.first.holder}'),
                rank: i + 1,
                title: g.first.holderName,
                sub: [
                  'دابەشی کرد: $given',
                  'لای ماوە: $left',
                  if (back > 0) 'گەڕایەوە: $back',
                ].join(' • '),
                value: '$taken دانە',
                share: top <= 0 ? 0 : taken / top,
                color: left > 0 ? AppColors.gold : AppColors.brand,
                chips: [
                  for (final l in g)
                    _ChipData(
                      '${l.item} ×${l.taken} (درا ${l.given}${l.open && l.remaining > 0 ? ' • ماوە ${l.remaining}' : ''})',
                      _colorOf(l.itemId),
                    ),
                ],
              );
            }(),
      ],
    );
  }

  Widget _search() => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      key: const Key('report-search'),
      onChanged: (v) => setState(() => _q = v.trim()),
      decoration: InputDecoration(
        isDense: true,
        hintText: 'گەڕان بە ناو...',
        prefixIcon: const Icon(Icons.search_rounded),
        filled: true,
        fillColor: AppColors.wash,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
      ),
    ),
  );

  Widget _workers(StoreReport r) {
    final sel = _sel;
    var list = r.workers.where((w) => _q.isEmpty || w.name.contains(_q) || w.team.contains(_q)).toList();
    if (sel != null) {
      list = list.where((w) => w.of(sel.name) > 0).toList()..sort((a, b) => b.of(sel.name).compareTo(a.of(sel.name)));
    }
    num score(RWorker w) => sel != null ? w.of(sel.name) : (r.value > 0 ? w.value : w.qty);
    final top = list.fold<num>(0, (a, w) => math.max(a, score(w)));
    return Column(
      children: [
        if (r.workers.length > 6) _search(),
        if (list.isEmpty)
          _Empty(sel == null ? 'هیچ کەرەستەیەک نەدراوە بە کرێکاران' : 'کەس «${sel.name}» ی نەبردووە')
        else
          for (var i = 0; i < list.length; i++)
            _Rank(
              key: Key('worker-${list[i].id}'),
              rank: i + 1,
              title: list[i].name,
              sub: [if (list[i].team.isNotEmpty) list[i].team, '${list[i].moves} جار'].join(' • '),
              value: sel != null
                  ? '${storeQty(list[i].of(sel.name))} ${sel.unit}'
                  : (r.value > 0 ? '${storeQty(list[i].value)} د.' : '${storeQty(list[i].qty)} دانە'),
              share: top <= 0 ? 0 : (score(list[i]) / top).toDouble(),
              color: sel == null ? AppColors.brand : _colorOf(sel.id),
              chips: [
                for (final l in list[i].items)
                  _ChipData(
                    '${l.item} ×${storeQty(l.qty)}'
                    '${l.replaced > 0 ? ' (گۆڕدرا ${storeQty(l.replaced)})' : ''}'
                    '${l.returned > 0 ? ' (گەڕاوە ${storeQty(l.returned)})' : ''}',
                    _colorOf(r.items.where((x) => x.name == l.item).firstOrNull?.id ?? 0),
                  ),
              ],
              onTap: () => _history(list[i].name, () => StoreService.history(worker: list[i].id, limit: 300)),
            ),
      ],
    );
  }

  /// کورتەی هەر تیمێک: چەند کەس، چی بردووە، چەندی گۆڕدرا (شکاو/ون/بەکەڵک نەماو)، و کێ زۆرترین گۆڕینی هەبووە
  Widget _teamsList(StoreReport r) {
    final sel = _sel;
    final groups = <String, List<RWorker>>{};
    for (final w in r.workers) {
      if (sel != null && w.of(sel.name) <= 0) continue;
      groups.putIfAbsent(w.team.isEmpty ? 'بێ تیم' : w.team, () => []).add(w);
    }
    num qtyOf(List<RWorker> ws) => ws.fold<num>(0, (a, w) => a + (sel != null ? w.of(sel.name) : w.qty));
    num replOf(RWorker w) =>
        w.items.where((l) => sel == null || l.item == sel.name).fold<num>(0, (a, l) => a + l.replaced);
    final teams = groups.entries.toList()..sort((a, b) => qtyOf(b.value).compareTo(qtyOf(a.value)));
    final top = teams.fold<num>(0, (a, e) => math.max(a, qtyOf(e.value)));
    if (teams.isEmpty) return _Empty(sel == null ? 'هیچ کەرەستەیەک نەدراوە بە کرێکاران' : 'کەس «${sel.name}» ی نەبردووە');
    return Column(children: [
      for (var i = 0; i < teams.length; i++)
        Builder(builder: (_) {
          final ws = teams[i].value;
          final repl = ws.fold<num>(0, (a, w) => a + replOf(w));
          final items = <String, (num, num)>{};
          for (final w in ws) {
            for (final l in w.items) {
              if (sel != null && l.item != sel.name) continue;
              final o = items[l.item] ?? (0, 0);
              items[l.item] = (o.$1 + l.qty, o.$2 + l.replaced);
            }
          }
          final worst = [...ws]..sort((a, b) => replOf(b).compareTo(replOf(a)));
          final w0 = worst.isEmpty || replOf(worst.first) <= 0 ? null : worst.first;
          return _Rank(
            key: Key('team-${teams[i].key}'),
            rank: i + 1,
            title: teams[i].key,
            sub: ['${ws.length} کەس', if (repl > 0) 'گۆڕین ${storeQty(repl)} جار'].join(' • '),
            value: '${storeQty(qtyOf(ws))} ${sel?.unit ?? 'دانە'}',
            share: top <= 0 ? 0 : (qtyOf(ws) / top).toDouble(),
            color: repl > 0 ? attOrange : AppColors.brand,
            chips: [
              for (final e in items.entries)
                _ChipData('${e.key} ×${storeQty(e.value.$1)}${e.value.$2 > 0 ? ' (گۆڕدرا ${storeQty(e.value.$2)})' : ''}',
                    _colorOf(r.items.where((x) => x.name == e.key).firstOrNull?.id ?? 0)),
              if (w0 != null) _ChipData('زۆرترین گۆڕین: ${w0.name} ×${storeQty(replOf(w0))}', attRed),
            ],
            onTap: () => setState(() {
              _list = _List.workers;
              _q = teams[i].key == 'بێ تیم' ? '' : teams[i].key;
            }),
          );
        }),
    ]);
  }

  Widget _vehicles(StoreReport r) {
    final list = r.vehicles.where((v) => _q.isEmpty || v.name.contains(_q) || (v.driver ?? '').contains(_q)).toList();
    final top = list.fold<num>(0, (a, v) => math.max(a, r.value > 0 ? v.value : v.fuel));
    return Column(
      children: [
        if (r.vehicles.length > 6) _search(),
        if (list.isEmpty)
          const _Empty('هیچ شتێک نەدراوە بە ئۆتۆمبێل')
        else
          for (var i = 0; i < list.length; i++)
            _Rank(
              key: Key('vehicle-${list[i].id}'),
              rank: i + 1,
              title: list[i].name,
              sub: list[i].driver == null ? 'بێ شۆفێر' : 'شۆفێر: ${list[i].driver}',
              value: r.value > 0 ? '${storeQty(list[i].value)} د.' : '${storeQty(list[i].fuel)} لیتر',
              share: top <= 0 ? 0 : ((r.value > 0 ? list[i].value : list[i].fuel) / top).toDouble(),
              color: _fuelC,
              chips: [
                if (list[i].fuel > 0) _ChipData('⛽ ${storeQty(list[i].fuel)} لیتر', _fuelC),
                if (list[i].parts > 0) _ChipData('پارچە ×${storeQty(list[i].parts)}', attBlue),
                if (list[i].workshop > 0) _ChipData('وەرشە ${storeQty(list[i].workshop)} د.', attRed),
                if (list[i].km > 0) _ChipData('${storeQty(list[i].km.round())} کم', AppColors.brand),
                if (list[i].per100 != null) _ChipData('${list[i].per100!.toStringAsFixed(1)} لیتر/١٠٠کم', _muted),
              ],
              onTap: () => _history(list[i].name, () => StoreService.history(vehicle: list[i].id, limit: 300)),
            ),
      ],
    );
  }

  Widget _drivers(StoreReport r) {
    final list = r.drivers.where((d) => _q.isEmpty || d.name.contains(_q)).toList();
    final top = list.fold<num>(0, (a, d) => math.max(a, d.fuel));
    return Column(
      children: [
        if (r.drivers.length > 6) _search(),
        if (list.isEmpty)
          const _Empty('هیچ گازێک بە ئۆتۆمبێلی شۆفێرێک نەدراوە')
        else
          for (var i = 0; i < list.length; i++)
            _Rank(
              key: Key('driver-${list[i].id}'),
              rank: i + 1,
              title: list[i].name,
              sub: list[i].vehicles.isEmpty ? '' : list[i].vehicles.join('، '),
              value: '${storeQty(list[i].fuel)} لیتر',
              share: top <= 0 ? 0 : (list[i].fuel / top).toDouble(),
              color: _fuelC,
              chips: [
                if (list[i].fuelValue > 0) _ChipData('${storeQty(list[i].fuelValue)} د.', _fuelC),
                if (list[i].km > 0) _ChipData('${storeQty(list[i].km.round())} کم', AppColors.brand),
                if (list[i].km >= 20 && list[i].fuel > 0)
                  _ChipData('${(list[i].fuel * 100 / list[i].km).toStringAsFixed(1)} لیتر/١٠٠کم', _muted),
              ],
            ),
      ],
    );
  }

  Widget _workshop(StoreReport r) {
    final top = r.workshop.fold<num>(0, (a, p) => math.max(a, p.value > 0 ? p.value : p.qty));
    return Column(
      children: [
        if (r.workshopValue > 0)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.soft(Color(0xFFFFF4E5)), borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Row(
              children: [
                Icon(Icons.build_circle_rounded, color: _fuelC),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'کۆی پارچەی مەخزەن بۆ وەرشە: ${storeQty(r.workshopValue)} دینار',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        if (r.workshop.isEmpty)
          const _Empty('لەم ماوەیەدا هیچ پارچەیەک لە مەخزەنەوە نەبراوە بۆ وەرشە')
        else
          for (var i = 0; i < r.workshop.length; i++)
            _Rank(
              rank: i + 1,
              title: r.workshop[i].item,
              sub: '${r.workshop[i].vehicles} ئۆتۆمبێل',
              value: '${storeQty(r.workshop[i].qty)} ${r.workshop[i].unit}',
              share: top <= 0 ? 0 : ((r.workshop[i].value > 0 ? r.workshop[i].value : r.workshop[i].qty) / top).toDouble(),
              color: attRed,
              chips: [if (r.workshop[i].value > 0) _ChipData('${storeQty(r.workshop[i].value)} د.', attRed)],
            ),
      ],
    );
  }

  void _history(String title, Future<List<StoreMove>> Function() loader) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => StoreHistoryPage(title: title, loader: loader)));
  }

  Widget _card({Key? key, required String title, Widget? trailing, required Widget child}) => Container(
    key: key,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: _line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _ChipData {
  const _ChipData(this.text, this.color);
  final String text;
  final Color color;
}

/// ڕیزێکی لیستی ڕیزکراو: پلە، ناو، ژمارە، هێڵی بەراورد و وردەکاری
class _Rank extends StatelessWidget {
  const _Rank({
    super.key,
    required this.rank,
    required this.title,
    required this.sub,
    required this.value,
    required this.share,
    required this.color,
    this.chips = const [],
    this.onTap,
  });
  final int rank;
  final String title, sub, value;
  final double share;
  final Color color;
  final List<_ChipData> chips;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final medal = switch (rank) {
      1 => AppColors.gold,
      2 => const Color(0xFFA9B4BC),
      3 => const Color(0xFFC98A5B),
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.wash,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: medal ?? AppColors.surface,
                    shape: BoxShape.circle,
                    border: medal == null ? Border.all(color: _line) : null,
                  ),
                  child: Text(
                    '$rank',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppText.sm,
                      color: medal == null ? _muted : Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
                                if (sub.isNotEmpty)
                                  Text(
                                    sub,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: _muted, fontSize: AppText.xs),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(value, style: TextStyle(fontWeight: FontWeight.w900, color: color, fontSize: AppText.md)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          minHeight: 5,
                          value: share.clamp(0, 1),
                          backgroundColor: AppColors.line,
                          color: color,
                        ),
                      ),
                      if (chips.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final c in chips)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: c.color.withValues(alpha: .1),
                                  borderRadius: BorderRadius.circular(AppRadius.sm),
                                ),
                                child: Text(
                                  c.text,
                                  style: TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w700, color: c.color),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 4),
                  Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Icon(Icons.chevron_right_rounded, color: _muted, size: 20),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
    child: Column(
      children: [
        Icon(Icons.inbox_rounded, color: _muted),
        const SizedBox(height: 6),
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: _muted)),
      ],
    ),
  );
}


/// کارتی «هاتن و وەسڵەکان»: هەموو ئەو شتانەی هاتوونەتە مەخزەن، بە پێی وەسڵ
class ReceiptsCard extends StatefulWidget {
  const ReceiptsCard({super.key, required this.from, required this.to});
  final DateTime from, to;

  @visibleForTesting
  static Future<List<StoreReceipt>> Function(DateTime from, DateTime to)? loader;

  @override
  State<ReceiptsCard> createState() => _ReceiptsCardState();
}

class _ReceiptsCardState extends State<ReceiptsCard> {
  List<StoreReceipt>? _rows;
  Object? _err;
  bool _all = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await (ReceiptsCard.loader ?? StoreService.receipts)(widget.from, widget.to);
      if (mounted) setState(() => _rows = r);
    } catch (e) {
      if (mounted) setState(() => _err = e);
    }
  }

  Future<void> _photo(String path) async {
    final url = await StoreService.receiptUrl(path);
    if (!mounted) return;
    if (url == null) return attSnack(context, 'وێنەکە نەدۆزرایەوە', ok: false);
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: InteractiveViewer(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            semanticLabel: 'وێنەی وەسڵ',
            errorBuilder: (_, _, _) => const Padding(
              padding: EdgeInsets.all(24),
              child: Text('وێنەکە بار نەبوو. ئینتەرنێت بپشکنە و دووبارە بیکەرەوە.', textAlign: TextAlign.center),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    Widget body;
    if (_err != null) {
      body = Text(friendlyError(_err!, 'نەتوانرا بار بکرێت'), style: const TextStyle(color: attRed));
    } else if (rows == null) {
      body = const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()));
    } else if (rows.isEmpty) {
      body = Text('لەم ماوەیەدا هیچ شتێک نەهاتووەتە مەخزەن.', style: TextStyle(color: _muted));
    } else {
      final groups = <String, List<StoreReceipt>>{};
      for (final r in rows) {
        (groups[r.group] ??= []).add(r);
      }
      final list = groups.values.toList();
      final cost = rows.fold<num>(0, (a, r) => a + (r.cost ?? 0));
      final withNo = list.where((g) => g.first.receiptNo?.isNotEmpty == true || g.first.photo != null).length;
      final shown = _all ? list : list.take(6).toList();
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          _pill('${list.length} جار هاتن'),
          _pill('$withNo بە وەسڵ'),
          if (cost > 0) _pill('${storeQty(cost)} دینار'),
        ]),
        const SizedBox(height: 10),
        for (final g in shown) _group(g),
        if (list.length > shown.length)
          TextButton(
            key: const Key('receipts-more'),
            onPressed: () => setState(() => _all = true),
            child: Text('بینینی هەمووی (${list.length})'),
          ),
      ]);
    }
    return Container(
      key: const Key('receipts-card'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: _line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.receipt_long_rounded, color: AppColors.brand),
          const SizedBox(width: 8),
          const Expanded(child: Text('هاتن و وەسڵەکان', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg))),
        ]),
        const SizedBox(height: 12),
        body,
      ]),
    );
  }

  Widget _pill(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.xl)),
        child: Text(t, style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: AppColors.deepText)),
      );

  Widget _group(List<StoreReceipt> g) {
    final f = g.first;
    final cost = g.fold<num>(0, (a, r) => a + (r.cost ?? 0));
    final head = [
      if (f.receiptNo?.isNotEmpty == true) 'وەسڵ ${f.receiptNo}' else 'بێ ژمارەی وەسڵ',
      if (f.supplier?.isNotEmpty == true) f.supplier!,
    ].join(' • ');
    final at = f.at;
    final sub = [
      if (at != null) '${at.year}/${at.month}/${at.day}',
      if (f.by != null) f.by!,
      if (cost > 0) '${storeQty(cost)} د',
    ].join(' • ');
    return Container(
      key: Key('receipt-${f.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(head, style: const TextStyle(fontWeight: FontWeight.w900)),
            Text(sub, style: TextStyle(fontSize: AppText.xs, color: _muted)),
            const SizedBox(height: 4),
            Text(g.map((r) => '${storeQty(r.qty)} ${r.unit} ${r.item}').join('، '),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.sm)),
          ]),
        ),
        if (f.photo != null)
          IconButton(
            key: Key('receipt-photo-${f.id}'),
            tooltip: 'وێنەی وەسڵ',
            onPressed: () => _photo(f.photo!),
            icon: Icon(Icons.image_rounded, color: AppColors.brand),
          ),
      ]),
    );
  }
}
