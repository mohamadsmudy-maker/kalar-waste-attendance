// lib/screens/store/store_report_screen.dart
//
// 📊 ڕاپۆرتی مەخزەن: هەفتە / مانگ / ساڵ
//   • کورتە: بەهای دراوە، گاز، کەرەستە، بەراورد لەگەڵ ماوەی پێشوو
//     (شریتی ماوە، کارتەکان، هێڵکاری و ڕیزەکان لە report_kit ـەوەن: هەموو ڕاپۆرتەکان یەک شێوەیان هەیە)
//   • چارتی ڕەوتی دان (ڕۆژ بە ڕۆژ، هەفتە بە هەفتە یان مانگ بە مانگ)
//   • کەرەستەکان: چەندی دراوە، گەڕاوەتەوە و هاتووە
//   • کرێکاران (کێ چی بردووە)، ئۆتۆمبێل، شۆفێران و وەرشە — ڕیزکراو
//   • Excel ـی هەمان ڕاپۆرت
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/file_export.dart';
import '../../services/store_lot_service.dart' show LotApi, StoreLot;
import '../../services/store_report.dart';
import '../../services/store_ledger.dart';
import '../../services/store_service.dart';
import '../../theme.dart';
import '../../widgets/app_window.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import '../reports/fuel_report_screen.dart';
import '../reports/report_kit.dart';
import '../workshop/workshop_screen.dart' show WorkshopReportScreen;
import 'store_history.dart';
import 'store_screen.dart' show storeItemIcon;

Color get _muted => AppColors.muted;
Color get _fuelC => AppColors.fuel;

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() => _error = null);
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

  RItem? get _sel => _item == null ? null : _r?.items.where((i) => i.id == _item).firstOrNull;

  // ───────────────────────── build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        appBar: AppBar(
          title: Column(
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
            ReportPeriodBar(range: _range, onChange: _go),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_error != null && _r == null) return attErrorView(friendlyError(_error!, 'نەتوانرا بار بکرێت'), _load);
    final r = _r;
    if (r == null) return const Center(child: CircularProgressIndicator());
    return ReportLayout(
      onRefresh: _load,
      left: [
        _hero(r),
        if (r.moves > 0) _itemChips(r),
        _chart(r),
        _itemsCard(r),
      ],
      right: [
        _lists(r),
        ReceiptsCard(key: ValueKey('receipts-${_range.from}-${_range.to}'), from: _range.from, to: _range.to),
      ],
    );
  }

  // ───────────────────────── کورتە ─────────────────────────

  ReportHero _hero(StoreReport r) {
    final priced = r.value > 0;
    final main = priced ? r.value : r.itemsQty;
    // دراون بەڵام نرخیان نەنووسراوە ← لە کۆی دینارەکەدا نین
    final free = [for (final i in r.items) if (i.given > 0 && i.value <= 0) i.name];
    return ReportHero(
      key: const Key('report-hero'),
      label: priced ? 'بەهای ئەو کەرەستە و گازەی دراوە' : 'ژمارەی ئەو کەرەستانەی دراون',
      value: storeQty(main),
      unit: priced ? 'دینار' : 'دانە',
      delta: reportDelta(main, priced ? r.prevValue : r.prevItems, _range.prevLabel),
      note: r.moves == 0
          ? null
          : !priced
              ? 'بۆ بینینی بەها بە دینار، لە کاتی «هاتن» نرخەکە بنووسە.'
              : free.isEmpty
                  ? null
                  : 'نرخی ${free.join('، ')} نەنووسراوە، بۆیە لەم کۆیەدا نییە.',
      minis: [
        (Icons.inventory_2_rounded, storeQty(r.itemsQty), 'کەرەستە'),
        (Icons.local_gas_station_rounded, storeQty(r.fuel), 'لیتر گاز'),
        (Icons.groups_rounded, '${r.people}', 'کارمەند'),
        (Icons.local_shipping_rounded, '${r.vehicleCount}', 'ئۆتۆمبێل'),
      ],
    );
  }

  // ───────────────────────── فلتەری کەرەستە ─────────────────────────

  Widget _itemChips(StoreReport r) {
    // تەنها ئەوانەی لەم ماوەیەدا جوڵەیان هەبووە
    final list = [
      for (final i in r.items)
        if (i.given > 0 || i.received > 0 || i.returned > 0 || i.id == _item) i,
    ]..sort((a, b) => (b.given > 0 ? 1 : 0).compareTo(a.given > 0 ? 1 : 0));
    final chips = [
      for (final i in [null, ...list])
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 6),
          child: ChoiceChip(
            key: Key('item-chip-${i?.id ?? 'all'}'),
            selected: _item == i?.id,
            showCheckmark: false,
            avatar: Icon(i == null ? Icons.apps_rounded : storeItemIcon(i.name, fuel: i.fuel),
                size: 17, color: _item == i?.id ? Colors.white : _muted),
            label: Text(i?.name ?? 'هەموو کەرەستەکان'),
            onSelected: (_) => setState(() => _item = i?.id),
          ),
        ),
    ];
    // شاشەی پان: هەمووی دیارە (چەند ڕیز)؛ مۆبایل: ڕاکێشان بە لادا
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 600
          ? Wrap(children: chips)
          : SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: chips)),
    );
  }

  // ───────────────────────── چارت ─────────────────────────

  Widget _chart(StoreReport r) {
    final sel = _sel;
    final priced = sel == null && r.value > 0;
    final names = {for (final i in r.items) i.id: i};
    // بۆ هەر خانەیەک: کۆ، و بەشەکانی (کەرەستە ← بڕ)
    final parts = <DateTime, Map<String, num>>{};
    for (final p in r.series) {
      final it = names[p.item];
      if (it == null) continue;
      final num v;
      if (sel != null) {
        if (p.item != sel.id) continue;
        v = p.qty;
      } else if (priced) {
        v = p.value;
      } else {
        if (it.fuel) continue; // گاز بە لیترە، تێکەڵ ناکرێت
        v = p.qty;
      }
      if (v <= 0) continue;
      final m = parts[DateTime(p.b.year, p.b.month, p.b.day)] ??= {};
      m[it.name] = (m[it.name] ?? 0) + v;
    }
    final every = switch (r.bucket) {
      'month' => 'مانگ بە مانگ',
      'week' => 'هەفتە بە هەفتە',
      _ => 'ڕۆژ بە ڕۆژ',
    };
    final unit = sel != null ? sel.unit : (priced ? 'دینار' : 'دانە');
    return ReportCard(
      key: const Key('report-chart'),
      title: 'ڕەوتی دان • $every',
      icon: Icons.bar_chart_rounded,
      trailing: Text(sel?.name ?? 'بە $unit', style: TextStyle(color: _muted, fontSize: AppText.sm)),
      child: ReportColumns(
        unit: unit,
        columns: [
          for (final b in r.buckets)
            () {
              final m = parts[DateTime(b.year, b.month, b.day)] ?? const <String, num>{};
              final by = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
              return ReportColumn(
                m.values.fold<num>(0, (a, v) => a + v),
                r.bucketLabel(b),
                switch (r.bucket) {
                  'month' => '${kuMonths[b.month - 1]} ${b.year}',
                  'week' => 'هەفتەی ${b.day}/${b.month}',
                  _ => '${b.day}/${b.month}/${b.year}',
                },
                by.length < 2 ? by.firstOrNull?.key : by.map((e) => '${e.key} ${storeQty(e.value)}').join(' • '),
              );
            }(),
        ],
      ),
    );
  }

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
    return ReportCard(
      key: const Key('report-items'),
      title: 'کەرەستەکان',
      icon: Icons.inventory_2_rounded,
      trailing: Text('${list.length} جۆر', style: TextStyle(color: _muted, fontSize: AppText.sm)),
      child: list.isEmpty
          ? const ReportEmpty('لەم ماوەیەدا هیچ جوڵەیەک نییە')
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (n, i) in list.indexed) ...[
                if (n > 0) Divider(height: 1, color: AppColors.line),
                InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: () => setState(() => _item = _item == i.id ? null : i.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ProIcon(storeItemIcon(i.name, fuel: i.fuel), color: i.fuel ? _fuelC : null),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(
                              child: Text(i.name,
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                            ),
                            Text('${storeQty(out(i))} ${i.unit}', style: const TextStyle(fontWeight: FontWeight.w900)),
                          ]),
                          const SizedBox(height: 6),
                          // گاز بە لیترە: لەگەڵ دانەدا بەراورد ناکرێت
                          ProMeter(i.fuel || maxGiven <= 0 ? (out(i) > 0 ? 1 : 0) : (out(i) / maxGiven).toDouble(),
                              color: i.fuel ? _fuelC : AppColors.brand, height: 5),
                          const SizedBox(height: 6),
                          Text(
                            [
                              if (i.people > 0) '${i.people} کەس',
                              if (held[i.id] case final h?) 'لای ${h.holders} چاودێر بۆ دابەشکردن: ${storeQty(h.qty)}',
                              if (i.vehicles > 0) '${i.vehicles} ئۆتۆمبێل',
                              if (i.replaced > 0) 'لە جیاتی شکاو/ون: ${storeQty(i.replaced)}',
                              if (i.returned > 0) 'گەڕاوە: ${storeQty(i.returned)}',
                              if (i.received > 0) 'هات: ${storeQty(i.received)}',
                              if (i.value > 0) '${storeQty(i.value)} دینار',
                              'ماوە: ${storeQty(i.onHand)}',
                            ].join('  •  '),
                            style: TextStyle(color: _muted, fontSize: AppText.sm, height: 1.5),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ],
            ]),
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
    return ReportCard(
      key: const Key('report-lists'),
      title: 'کێ چی بردووە',
      icon: Icons.groups_rounded,
      trailing: sel == null ? null : ProTag('تەنها ${sel.name}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ReportTabs<_List>(
          tabs: tabs,
          value: _list,
          keyOf: (k) => Key('list-${k.name}'),
          onChanged: (k) => setState(() => _list = k),
        ),
        const SizedBox(height: 6),
        switch (_list) {
          _List.workers => _workers(r),
          _List.supervisors => _supervisors(),
          _List.teams => _teamsList(r),
          _List.vehicles => _vehicles(r),
          _List.drivers => _drivers(r),
          _List.workshop => _workshop(r),
        },
      ]),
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
          const ReportEmpty('هیچ کەرەستەیەک بۆ دابەشکردن نەدراوە بە چاودێران')
        else
          for (var i = 0; i < rows.length; i++)
            () {
              final g = rows[i];
              final taken = g.fold<int>(0, (s, l) => s + l.taken);
              final given = g.fold<int>(0, (s, l) => s + l.given);
              final left = g.fold<int>(0, (s, l) => s + (l.open ? l.remaining : 0));
              final back = g.fold<int>(0, (s, l) => s + (l.returned ?? l.back));
              return ReportRank(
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
                    ('${l.item} ×${l.taken} (درا ${l.given}${l.open && l.remaining > 0 ? ' • ماوە ${l.remaining}' : ''})', _muted),
                ],
              );
            }(),
      ],
    );
  }

  Widget _search() => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 6),
    child: TextField(
      key: const Key('report-search'),
      onChanged: (v) => setState(() => _q = v.trim()),
      decoration: const InputDecoration(hintText: 'گەڕان بە ناو…', prefixIcon: Icon(Icons.search_rounded)),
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
          ReportEmpty(sel == null ? 'هیچ کەرەستەیەک نەدراوە بە کرێکاران' : 'کەس «${sel.name}» ی نەبردووە')
        else
          for (var i = 0; i < list.length; i++)
            ReportRank(
              key: Key('worker-${list[i].id}'),
              rank: i + 1,
              title: list[i].name,
              sub: [if (list[i].team.isNotEmpty) list[i].team, '${list[i].moves} جار'].join(' • '),
              value: sel != null ? '${storeQty(list[i].of(sel.name))} ${sel.unit}' : _worth(list[i]),
              share: top <= 0 ? 0 : (score(list[i]) / top).toDouble(),
              color: AppColors.brand,
              chips: [
                for (final l in list[i].items)
                  (
                    '${l.item} ×${storeQty(l.qty)}'
                        '${l.replaced > 0 ? ' (گۆڕدرا ${storeQty(l.replaced)})' : ''}'
                        '${l.returned > 0 ? ' (گەڕاوە ${storeQty(l.returned)})' : ''}',
                    _muted
                  ),
              ],
              onTap: () => _history(list[i].name, () => StoreService.history(worker: list[i].id, limit: 300)),
            ),
      ],
    );
  }

  /// بەهای ئەوەی بردوویەتی؛ ئەگەر نرخی نەبێت بڕەکەی (نەک «0 دینار»)
  String _worth(RWorker w) {
    if (w.value > 0) return '${storeQty(w.value)} دینار';
    final units = {for (final l in w.items) l.unit};
    return '${storeQty(w.qty)} ${units.length == 1 ? units.first : 'دانە'}';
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
    if (teams.isEmpty) return ReportEmpty(sel == null ? 'هیچ کەرەستەیەک نەدراوە بە کرێکاران' : 'کەس «${sel.name}» ی نەبردووە');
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
          return ReportRank(
            key: Key('team-${teams[i].key}'),
            rank: i + 1,
            title: teams[i].key,
            sub: ['${ws.length} کەس', if (repl > 0) 'گۆڕین ${storeQty(repl)} جار'].join(' • '),
            value: '${storeQty(qtyOf(ws))} ${sel?.unit ?? 'دانە'}',
            share: top <= 0 ? 0 : (qtyOf(ws) / top).toDouble(),
            color: AppColors.brand,
            chips: [
              for (final e in items.entries)
                ('${e.key} ×${storeQty(e.value.$1)}${e.value.$2 > 0 ? ' (گۆڕدرا ${storeQty(e.value.$2)})' : ''}', _muted),
              if (w0 != null) ('زۆرترین گۆڕین: ${w0.name} ×${storeQty(replOf(w0))}', AppColors.danger),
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
          const ReportEmpty('هیچ شتێک نەدراوە بە ئۆتۆمبێل')
        else
          for (var i = 0; i < list.length; i++)
            ReportRank(
              key: Key('vehicle-${list[i].id}'),
              rank: i + 1,
              title: list[i].name,
              sub: list[i].driver == null ? 'بێ شۆفێر' : 'شۆفێر: ${list[i].driver}',
              // نرخ نەنووسراوە ← لیترەکەی، نەک «0 دینار»
              value: list[i].value > 0 ? '${storeQty(list[i].value)} دینار' : '${storeQty(list[i].fuel)} لیتر',
              share: top <= 0 ? 0 : ((r.value > 0 ? list[i].value : list[i].fuel) / top).toDouble(),
              color: _fuelC,
              chips: [
                if (list[i].fuel > 0) ('گاز ${storeQty(list[i].fuel)} لیتر', _muted),
                if (list[i].parts > 0) ('پارچە ×${storeQty(list[i].parts)}', _muted),
                if (list[i].workshop > 0) ('وەرشە ${storeQty(list[i].workshop)} دینار', _muted),
                if (list[i].km > 0) ('${storeQty(list[i].km.round())} کم', _muted),
                if (list[i].per100 != null) ('${list[i].per100!.toStringAsFixed(1)} لیتر بۆ هەر 100 کم', _muted),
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
          const ReportEmpty('هیچ گازێک بە ئۆتۆمبێلی شۆفێرێک نەدراوە')
        else
          for (var i = 0; i < list.length; i++)
            ReportRank(
              key: Key('driver-${list[i].id}'),
              rank: i + 1,
              title: list[i].name,
              sub: list[i].vehicles.isEmpty ? '' : list[i].vehicles.join('، '),
              value: '${storeQty(list[i].fuel)} لیتر',
              share: top <= 0 ? 0 : (list[i].fuel / top).toDouble(),
              color: _fuelC,
              chips: [
                if (list[i].fuelValue > 0) ('${storeQty(list[i].fuelValue)} دینار', _muted),
                if (list[i].km > 0) ('${storeQty(list[i].km.round())} کم', _muted),
                if (list[i].km >= 20 && list[i].fuel > 0)
                  ('${(list[i].fuel * 100 / list[i].km).toStringAsFixed(1)} لیتر بۆ هەر 100 کم', _muted),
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
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: ProHint('کۆی پارچەی مەخزەن بۆ وەرشە: ${storeQty(r.workshopValue)} دینار',
                icon: Icons.build_circle_rounded, color: AppColors.fg(AppColors.brand)),
          ),
        if (r.workshop.isEmpty)
          const ReportEmpty('لەم ماوەیەدا هیچ پارچەیەک لە مەخزەنەوە نەبراوە بۆ وەرشە')
        else
          for (var i = 0; i < r.workshop.length; i++)
            ReportRank(
              rank: i + 1,
              title: r.workshop[i].item,
              sub: '${r.workshop[i].vehicles} ئۆتۆمبێل',
              value: '${storeQty(r.workshop[i].qty)} ${r.workshop[i].unit}',
              share: top <= 0 ? 0 : ((r.workshop[i].value > 0 ? r.workshop[i].value : r.workshop[i].qty) / top).toDouble(),
              color: AppColors.brand,
              chips: [if (r.workshop[i].value > 0) ('${storeQty(r.workshop[i].value)} دینار', _muted)],
            ),
      ],
    );
  }

  void _history(String title, Future<List<StoreMove>> Function() loader) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => StoreHistoryPage(title: title, loader: loader)));
  }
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
    await showPhotoViewer(context, NetworkImage(url), title: 'وێنەی وەسڵ');
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    Widget body;
    if (_err != null) {
      body = Text(friendlyError(_err!, 'نەتوانرا بار بکرێت'), style: TextStyle(color: AppColors.fg(AppColors.danger)));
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
        Wrap(spacing: 6, runSpacing: 6, children: [
          ProTag('${list.length} جار هاتن'),
          ProTag('$withNo بە وەسڵ'),
          if (cost > 0) ProTag('${storeQty(cost)} دینار'),
        ]),
        const SizedBox(height: 6),
        for (final (i, g) in shown.indexed) ...[if (i > 0) Divider(height: 1, color: AppColors.line), _group(g)],
        if (list.length > shown.length)
          TextButton(
            key: const Key('receipts-more'),
            onPressed: () => setState(() => _all = true),
            child: Text('بینینی هەمووی (${list.length})'),
          ),
      ]);
    }
    return ReportCard(key: const Key('receipts-card'), title: 'هاتن و وەسڵەکان', icon: Icons.receipt_long_rounded, child: body);
  }

  Widget _group(List<StoreReceipt> g) {
    final f = g.first;
    final cost = g.fold<num>(0, (a, r) => a + (r.cost ?? 0));
    final head = [
      if (f.receiptNo?.isNotEmpty == true) 'وەسڵ ${f.receiptNo}' else 'بێ ژمارەی وەسڵ',
      if (f.supplier?.isNotEmpty == true) f.supplier!,
    ].join(' • ');
    final at = f.at;
    final sub = [
      if (at != null) '${at.day}/${at.month}/${at.year}',
      if (f.by != null) f.by!,
      if (cost > 0) '${storeQty(cost)} دینار',
    ].join(' • ');
    return Padding(
      key: Key('receipt-${f.id}'),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(g.map((r) => '${storeQty(r.qty)} ${r.unit} ${r.item}').join('، '),
                style: const TextStyle(fontWeight: FontWeight.w900, height: 1.5)),
            Text(head, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: AppText.sm, height: 1.5)),
            Text(sub, style: TextStyle(fontSize: AppText.sm, color: _muted, height: 1.5)),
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
