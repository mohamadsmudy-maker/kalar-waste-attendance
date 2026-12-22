import 'dart:typed_data';
// lib/screens/store/store_screen.dart
//
// 📦 مەخزەن: کەرەستە (بڕی ماوە)، ئۆتۆمبێلەکان (کیلۆمەتر و گاز)، مێژوو.
// دوگمەی سەرەکی «دان»: QR ـی باجی کرێکار یان ستیکەری ئۆتۆمبێل دەخوێنێتەوە.
import '../receipts_screen.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/attendance_service.dart' show AttendanceService;
import '../../services/store_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../worker_profile_screen.dart' show WorkerProfileScreen, ProfileMode;
import '../../services/store_report.dart' show ReportSpan, kuMonths;
import '../../services/store_ledger.dart';
import '../reports/fuel_report_screen.dart';
import 'fuel_quota_screen.dart';
import 'store_issue_screen.dart';
import 'store_lots_screen.dart';
import 'store_report_screen.dart';
import 'store_widgets.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/app_sheet.dart';

Color get _deep => AppColors.brandDeep;
Color get _bg => AppColors.wash;
Color get _line => AppColors.line;
Color get _muted => AppColors.muted;
Color get _gold => AppColors.gold;
Color get _fuelC => AppColors.fuel;

String _ago(DateTime? t) {
  if (t == null) return '—';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 60) return '${d.inMinutes < 1 ? 1 : d.inMinutes} خولەک لەمەوبەر';
  if (d.inHours < 24) return '${d.inHours} کاتژمێر لەمەوبەر';
  if (d.inDays < 30) return '${d.inDays} ڕۆژ لەمەوبەر';
  return '${t.year}/${t.month}/${t.day}';
}

String storeDate(DateTime t) => '${t.year}/${t.month}/${t.day} ${attTime(t)}';

class StoreScreen extends StatefulWidget {
  const StoreScreen({
    super.key,
    this.admin = false,
    this.preview,
    this.previewFuel = const [],
    this.initialTab = 0,
    this.fuelOnly = false,
  });

  /// 0 = کەرەستە (یان گاز)، 1 = مێژوو
  final int initialTab;

  /// true = پەڕەی «گاز» (جیا لە مەخزەن): تەنها گازی ئۆتۆمبێل و مێژووی گاز
  final bool fuelOnly;

  /// بۆ تاقیکردنەوە و وێنە: گازی نائاسایی
  final List<FuelAlert> previewFuel;

  final bool admin;

  /// بۆ تاقیکردنەوە و وێنە: (کەرەستە، ئۆتۆمبێل، مێژوو)
  final (List<StoreItem>, List<StoreVehicle>, List<StoreMove>)? preview;

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  List<StoreItem>? _items;
  List<StoreVehicle>? _vehicles;
  List<StoreMove>? _moves;
  bool _error = false;

  /// گازی نائاسایی ٣٠ ڕۆژی ڕابردوو (تەنها ئەدمین)
  List<FuelAlert> _fuelAlerts = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = widget.preview;
    if (p != null) {
      setState(() {
        _items = p.$1;
        _vehicles = p.$2;
        _moves = p.$3;
        _fuelAlerts = widget.previewFuel;
      });
      return;
    }
    setState(() => _error = false);
    try {
      final r = await Future.wait([StoreService.stock(), StoreService.vehicles(), StoreService.history()]);
      if (!mounted) return;
      setState(() {
        _items = r[0] as List<StoreItem>;
        _vehicles = r[1] as List<StoreVehicle>;
        _moves = r[2] as List<StoreMove>;
      });
    } catch (e) {
      debugPrint('⚠️ store: $e');
      if (mounted) setState(() => _error = true);
    }
    if (widget.admin) {
      try {
        final now = DateTime.now();
        final f = await StoreService.fuelAlerts(now.subtract(const Duration(days: 30)), now);
        if (mounted) setState(() => _fuelAlerts = f);
      } catch (e) {
        debugPrint('⚠️ fuel alerts: $e');
      }
    }
  }

  void _openFuelAlerts() => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => FuelAlertsPage(alerts: _fuelAlerts)),
  );

  void _openCounts([StoreItem? it]) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => StoreCountsPage(title: it == null ? 'ژماردنەکان' : 'ژماردنی ${it.name}', item: it?.id),
    ),
  );

  Future<void> _issue({StoreTarget? to, StoreItem? item}) async {
    final items = _items;
    if (items == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => StoreIssueScreen(items: items, target: to, item: item, vehicles: _vehicles ?? const []),
      ),
    );
    if (changed != false) _load(); // null: گەڕانەوە یان چوون بۆ «بە کۆمەڵ»
  }

  void _reports([ReportSpan span = ReportSpan.month]) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => StoreReportScreen(initial: span)));
  }

  Future<void> _receive([StoreItem? item]) async {
    // مەخزەن: تەنها کەرەستە؛ پەڕەی گاز: تەنها گاز
    final items = (_items ?? const <StoreItem>[]).where((i) => i.active && i.fuel == widget.fuelOnly).toList();
    if (items.isEmpty) return;
    final initial = items.where((i) => i.id == item?.id).firstOrNull;
    final ok = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: BoxConstraints(maxWidth: items.length > 1 ? 1080 : 620),
      builder: (_) => StoreReceiveSheet(items: items, initial: initial),
    );
    if (ok == true && mounted) {
      attSnack(context, widget.fuelOnly ? 'هاتنی گاز تۆمار کرا' : 'هاتنی کەرەستە تۆمار کرا');
      _load();
    }
  }

  Future<void> _odometer(StoreVehicle v) async {
    final c = TextEditingController(text: v.odometer?.toString() ?? '');
    final km = await showDialog<int>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: Text('کیلۆمەتری ${v.label}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ئەو ژمارەیەی ئێستا لەسەر کیلۆمەتری ئۆتۆمبێلەکە دەیبینیت بنووسە. '
                'دوای ئەوە ئەپەکە خۆی کیلۆمەترەکە زیاد دەکات بەپێی ڕۆیشتنی شۆفێرەکەی.',
                style: TextStyle(fontSize: AppText.sm, height: 1.5, color: _muted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: c,
                autofocus: true,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(suffixText: 'کم', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), ''))),
              child: const Text('پاشەکەوتکردن'),
            ),
          ],
        ),
      ),
    );
    c.dispose();
    if (km == null || !mounted) return;
    try {
      final r = await StoreService.setOdometer(v.id, km);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'کیلۆمەتر تۆمار کرا ✅' : StoreService.message(r), ok: r == 'ok');
      if (r == 'ok') _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _keepers() async {
    await showAppSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _KeepersSheet(),
    );
  }

  Future<void> _itemEdit([StoreItem? it]) async {
    final ok = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ItemSheet(item: it, admin: widget.admin),
    );
    if (ok == true && mounted) _load();
  }

  Future<void> _count(StoreItem it) async {
    final c = TextEditingController(text: storeQty(it.onHand).replaceAll(',', ''));
    final v = await showDialog<num>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: Text('ژماردنی ${it.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'بەپێی سیستەم: ${storeQty(it.onHand)} ${it.unit}. ئەوەی بەڕاستی لە مەخزەندایە بنووسە.',
                style: TextStyle(color: _muted, height: 1.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: c,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(suffixText: it.unit, border: const OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, num.tryParse(c.text.trim())),
              child: const Text('تۆمارکردنی ژماردن'),
            ),
          ],
        ),
      ),
    );
    c.dispose();
    if (v == null || !mounted) return;
    try {
      final r = await StoreService.adjust(it.id, v);
      if (!mounted) return;
      if (r.status != 'ok' && r.status != 'same') return attSnack(context, StoreService.message(r.status), ok: false);
      if (r.status == 'ok') _load();
      final value = it.avgPrice == null ? null : (r.diff.abs() * it.avgPrice!).round();
      await showDialog<void>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AttAlert(
            icon: Icon(
              r.diff == 0 ? Icons.verified_rounded : (r.diff < 0 ? Icons.warning_amber_rounded : Icons.add_task_rounded),
              color: r.diff < 0 ? attRed : AppColors.present,
              size: 40,
            ),
            title: Text(
              r.diff == 0
                  ? 'ڕێکە، هیچ جیاوازییەک نییە'
                  : r.diff < 0
                  ? '${storeQty(-r.diff)} ${it.unit} کەمە'
                  : '${storeQty(r.diff)} ${it.unit} زیادە',
              textAlign: TextAlign.center,
            ),
            content: Text(
              [
                'بەپێی سیستەم: ${storeQty(r.expected)} ${it.unit}',
                'ژمێردرا: ${storeQty(v)} ${it.unit}',
                if (value != null && r.diff != 0) 'بەها: ≈ ${storeQty(value)} دینار',
                if (r.diff != 0) 'بڕی مەخزەن بە ژمارە ڕاستەقینەکە ڕاست کرایەوە و ژماردنەکە تۆمار کرا.',
              ].join('\n'),
              textAlign: TextAlign.center,
              style: const TextStyle(height: 1.7),
            ),
            actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('باشە'))],
          ),
        ),
      );
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _giveBack(StoreMove m) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('گەڕانەوە بۆ مەخزەن'),
          content: Text('${storeQty(m.qty)} ${m.unit} ${m.item} لە ${m.worker ?? ''} وەرگیرایەوە؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('بەڵێ، گەڕایەوە')),
          ],
        ),
      ),
    );
    if (yes != true || !mounted) return;
    try {
      final r = await StoreService.giveBack(m.id);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'گەڕایەوە بۆ مەخزەن ✅' : StoreService.message(r), ok: r == 'ok');
      if (r == 'ok') _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  void _itemMenu(StoreItem it) async {
    final v = await showAppSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final low = it.low;
        final c = it.onHand <= 0 ? AppColors.muted : (low ? attRed : attGreen);
        Widget act(String key, IconData icon, Color color, String title, String sub) => Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: InkWell(
                key: Key('item-act-$key'),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                onTap: () => Navigator.pop(ctx, key),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 104),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: _line),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                          color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
                      child: Icon(icon, color: color, size: 20),
                    ),
                    const SizedBox(height: 10),
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
                    Text(sub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: AppText.xs, color: _muted)),
                  ]),
                ),
              ),
            );
        final acts = [
          act('out', Icons.outbox_rounded, _gold, 'دان', 'بە کرێکار یان ئۆتۆمبێل'),
          act('in', Icons.move_to_inbox_rounded, attGreen, 'هاتن', 'داخلکردن بۆ مەخزەن'),
          act('hist', Icons.history_rounded, attBlue, 'مێژوو', 'هەموو جوڵەکانی'),
          act('count', Icons.fact_check_rounded, const Color(0xFF6A4FB3), it.fuel ? 'پێوانەی تانک' : 'ژماردن',
              'ژمارەی ڕاستەقینە بنووسە'),
          act('counts', Icons.rule_rounded, const Color(0xFF2F5597), 'مێژووی ژماردن', 'جیاوازییە تۆمارکراوەکان'),
          act('edit', Icons.edit_rounded, _muted, 'دەستکاری', 'ناو، یەکە، کەمترین بڕ'),
        ];
        final facts = [
          if (it.avgMonth > 0) ('بەکارهێنانی مانگانە', '≈ ${storeQty(it.avgMonth)} ${it.unit}'),
          if (it.buySuggestion != null) ('پێشنیاری کڕین', '${storeQty(it.buySuggestion!)} ${it.unit}'),
          if (it.lifeDays != null) ('ماوەی بەکارهێنان', '${it.lifeDays} ڕۆژ'),
        ];
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Container(
                key: const Key('item-menu'),
                decoration: BoxDecoration(
                  color: AppColors.wash,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(color: _line, borderRadius: BorderRadius.circular(4)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // سەری کەرەستەکە: ئایکۆن، ناو، ماوە
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFF0F3B2A), Color(0xFF1B5E43)]),
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                        ),
                        child: Row(children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.lg)),
                            child: Icon(_itemIcon(it), color: _gold, size: 26),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(it.name,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.xl)),
                              Text(
                                  it.onHand <= 0
                                      ? 'نەماوە'
                                      : low
                                          ? 'کەمە • کەمترین: ${storeQty(it.minQty)}'
                                          : 'لە مەخزەندایە',
                                  style: TextStyle(color: Colors.white.withValues(alpha: .75), fontSize: AppText.sm)),
                            ]),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(storeQty(it.onHand),
                                style: TextStyle(
                                    color: c == attRed ? const Color(0xFFFF9E94) : Colors.white,
                                    fontFamily: AppTheme.display,
                                    fontWeight: FontWeight.w900,
                                    fontSize: AppText.h1)),
                            Text('${it.unit} ماوە',
                                style: TextStyle(color: Colors.white.withValues(alpha: .75), fontSize: AppText.xs)),
                          ]),
                        ]),
                      ),
                      if (facts.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Row(children: [
                          for (final (i, f) in facts.indexed) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(AppRadius.lg),
                                    border: Border.all(color: _line)),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(f.$1, style: TextStyle(fontSize: AppText.xs, color: _muted)),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Text(f.$2,
                                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
                                  ),
                                ]),
                              ),
                            ),
                          ],
                        ]),
                      ],
                      const SizedBox(height: 12),
                      LayoutBuilder(builder: (context, box) {
                        final cols = box.maxWidth >= 560 ? 3 : 2;
                        final w = (box.maxWidth - 10 * (cols - 1)) / cols;
                        return Wrap(spacing: 10, runSpacing: 10, children: [
                          for (final a in acts) SizedBox(width: w, child: a),
                        ]);
                      }),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    switch (v) {
      case 'out':
        _issue(item: it);
      case 'in':
        _receive(it);
      case 'hist':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => StoreHistoryPage(
              title: it.name,
              loader: () => StoreService.history(item: it.id),
            ),
          ),
        );
      case 'edit':
        _itemEdit(it);
      case 'count':
        _count(it);
      case 'counts':
        _openCounts(it);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 2,
        initialIndex: widget.initialTab.clamp(0, 1),
        child: Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            backgroundColor: _deep,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.fuelOnly ? 'گاز' : 'مەخزەن', style: const TextStyle(fontWeight: FontWeight.w900)),
                Text(
                  widget.fuelOnly ? 'گازی ئۆتۆمبێلەکان' : 'کەرەستە و ئامرازەکان',
                  style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: AppText.sm),
                ),
              ],
            ),
            actions: [
              if (!widget.fuelOnly)
                IconButton(
                  key: const Key('store-open-gas'),
                  tooltip: 'گاز',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StoreScreen(
                        admin: widget.admin,
                        fuelOnly: true,
                        preview: widget.preview,
                        previewFuel: widget.previewFuel,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.local_gas_station_rounded),
                ),
              IconButton(
                key: const Key('store-reports'),
                tooltip: 'ڕاپۆرت و چارت',
                onPressed: _reports,
                icon: const Icon(Icons.insights_rounded),
              ),
              if (widget.admin)
                IconButton(
                  tooltip: 'بەرپرسانی مەخزەن',
                  onPressed: _keepers,
                  icon: const Icon(Icons.manage_accounts_rounded),
                ),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: PopupMenuButton<String>(
                  key: const Key('store-more'),
                  tooltip: 'ئامرازەکانی تر',
                  position: PopupMenuPosition.under,
                  onSelected: _runTool,
                  itemBuilder: (_) => [
                    for (final t in _tools())
                      PopupMenuItem(
                        value: t.$1,
                        child: Row(children: [
                          Icon(t.$2, color: _deep, size: 22),
                          const SizedBox(width: 12),
                          Flexible(child: Text(t.$3, style: const TextStyle(fontWeight: FontWeight.w700))),
                        ]),
                      ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: Colors.white24),
                    ),
                    // شاشەی پان: ئامرازەکان لە پانێڵی لای ڕاستیش دیارن، بۆیە لێرە تەنها ئایکۆنە
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.apps_rounded, color: Colors.white, size: 20),
                      if (MediaQuery.sizeOf(context).width < _wideAt) ...[
                        const SizedBox(width: 6),
                        const Text('ئامرازەکان', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                      ],
                    ]),
                  ),
                ),
              ),
            ],
            bottom: TabBar(
              indicatorColor: _gold,
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white60,
              labelStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md),
              tabs: [
                Tab(text: widget.fuelOnly ? 'گازی ئۆتۆمبێل' : 'کەرەستە'),
                const Tab(text: 'مێژوو'),
              ],
            ),
          ),
          body: _error
              ? attErrorView('نەتوانرا بار بکرێت', _load)
              : _items == null
              ? const Center(child: CircularProgressIndicator())
              : Column(children: [
                  const DenialsBanner(src: 'store'),
                  Expanded(child: TabBarView(children: [widget.fuelOnly ? _vehicleTab() : _stockTab(), _historyTab()])),
                ]),
          bottomNavigationBar: _items == null || MediaQuery.sizeOf(context).width >= _wideAt
              ? null
              : SafeArea(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      border: Border(top: BorderSide(color: _line)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: SizedBox(
                            height: 54,
                            child: FilledButton.icon(
                              key: const Key('store-give'),
                              style: FilledButton.styleFrom(
                                backgroundColor: _deep,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                              ),
                              onPressed: () => _issue(),
                              icon: Icon(Icons.qr_code_scanner_rounded, color: _gold),
                              label: const Text('دان', style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 54,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.deepText,
                                side: BorderSide(color: _deep, width: 1.4),
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                              ),
                              onPressed: () => _receive(),
                              icon: const Icon(Icons.move_to_inbox_rounded),
                              label: const Text('هاتن', style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 54,
                            child: OutlinedButton.icon(
                              key: const Key('store-lots-mobile'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.deepText,
                                side: BorderSide(color: _deep, width: 1.4),
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                              ),
                              onPressed: _lots,
                              icon: const Icon(Icons.groups_rounded),
                              label: const FittedBox(
                                child: Text('بە کۆمەڵ', style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800)),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _wrap(Widget child) => RefreshIndicator(
    onRefresh: _load,
    child: LayoutBuilder(
      builder: (context, c) {
        final side = c.maxWidth > 1000 ? (c.maxWidth - 960) / 2 : 12.0;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: side),
          child: child,
        );
      },
    ),
  );

  // ── کەرەستە ──
  static const _wideAt = 1100.0;

  /// کەرەستەیەک کە هاتبوو و ئێستا کەمە یان نەماوە
  /// کەم بووە، نەماوە یان هێشتا نەهاتووە ← پێویستی بە هاتنە
  /// جوڵەی گاز (سووتەمەنی) — لە کەرەستە جیا دەکرێتەوە
  bool _isFuelMove(StoreMove m) => (_items ?? const <StoreItem>[]).any((i) => i.fuel && i.name == m.item);

  /// مێژوو: false = کەرەستە (مەخزەن)، true = گاز (پەڕەی گاز)
  bool get _histFuel => widget.fuelOnly;

  static bool _needs(StoreItem i) => i.active && !i.fuel && i.low;

  /// هێشتا هیچی بۆ نەهاتووە
  static bool _never(StoreItem i) => i.active && i.inQty <= 0 && i.onHand <= 0;

  Widget _stockTab() {
    final items = _items!;
    final rest = items.where((i) => !i.fuel).toList()
      ..sort((a, b) {
        int rank(StoreItem i) => !i.active
            ? 3
            : _needs(i)
            ? 0
            : _never(i)
            ? 2
            : 1;
        return rank(a).compareTo(rank(b));
      });
    final empty = items.every((i) => i.inQty <= 0 && i.onHand <= 0);
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= _wideAt;
        final main = <Widget>[
          _overview(wide),
          const SizedBox(height: 12),
          _reportBanner(),
          const SizedBox(height: 16),
          if (empty) ...[_emptyStore(), const SizedBox(height: 16)],
          _sectionTitle('کەرەستەکان', '${rest.where((i) => i.active).length} جۆر'),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 270,
              mainAxisExtent: 172,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
            ),
            itemCount: rest.length,
            itemBuilder: (_, i) => _ItemTile(
              item: rest[i],
              state: !rest[i].active
                  ? _Stock.off
                  : _never(rest[i])
                  ? _Stock.never
                  : rest[i].onHand <= 0
                  ? _Stock.out
                  : rest[i].low
                  ? _Stock.low
                  : _Stock.ok,
              onTap: () => _itemMenu(rest[i]),
            ),
          ),
          if (!wide && _items!.any((i) => _needs(i) || (!i.fuel && i.buySuggestion != null))) ...[
            const SizedBox(height: 18),
            _needsPanel(),
          ],
          if (!wide) ...[const SizedBox(height: 22), _recent(5)],
        ];
        return RefreshIndicator(
          onRefresh: _load,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1480),
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ListView(padding: const EdgeInsets.fromLTRB(12, 20, 28, 28), children: main),
                        ),
                        SizedBox(
                          width: 380,
                          child: ListView(
                            padding: const EdgeInsetsDirectional.fromSTEB(28, 20, 0, 28),
                            children: [_actionsPanel(), const SizedBox(height: 16), _toolsPanel(), const SizedBox(height: 16), _needsPanel(), _recent(8)],
                          ),
                        ),
                      ],
                    )
                  : ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 24), children: main),
            ),
          ),
        );
      },
    );
  }

  Widget _sectionTitle(String t, [String? sub]) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
      if (sub != null) ...[const SizedBox(width: 8), Text(sub, style: TextStyle(color: _muted, fontSize: AppText.sm))],
    ],
  );

  /// ژمارە سەرەکییەکانی مەخزەن
  Widget _overview(bool wide) {
    final items = _items!;
    final now = DateTime.now();
    final active = items.where((i) => i.active && !i.fuel).length;
    final needs = items.where(_needs).length;
    final never = items.where((i) => _never(i) && !i.fuel).length;
    final outs = (_moves ?? const <StoreMove>[])
        .where((m) => (m.kind == 'out' || m.kind == 'lot') && !_isFuelMove(m) && m.at.year == now.year && m.at.month == now.month)
        .length;
    num value = 0;
    for (final i in items) {
      if (i.avgPrice != null && i.onHand > 0) value += i.onHand * i.avgPrice!;
    }
    final cards = [
      _Kpi(Icons.inventory_2_rounded, 'جۆری کەرەستە', '$active', AppColors.brand),
      _Kpi(
        Icons.report_gmailerrorred_rounded,
        'پێویستی بە هاتنە',
        '$needs',
        needs > 0 ? attRed : AppColors.present,
        note: never > 0 ? '$never هێشتا نەهاتووە' : null,
      ),
      _Kpi(Icons.outbox_rounded, 'دانی ئەم مانگە', '$outs', _fuelC, note: 'جار • بینینی ڕاپۆرت', onTap: _reports),
      _Kpi(
        Icons.payments_rounded,
        'بەهای ماوە',
        value > 0 ? storeQty(value.round()) : '—',
        attBlue,
        note: value > 0 ? 'دینار' : 'نرخ لە کاتی هاتن بنووسە',
      ),
    ];
    return LayoutBuilder(
      builder: (_, c) {
        final perRow = c.maxWidth >= 640 ? 4 : 2;
        final w = (c.maxWidth - 10 * (perRow - 1)) / perRow;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (final k in cards) SizedBox(width: w, child: k)],
        );
      },
    );
  }

  /// چوونە ناو ڕاپۆرت: هەفتە / مانگ / ساڵ
  /// گازی نائاسایی (ئەدمین)
  Widget _fuelAlertCard() {
    final a = _fuelAlerts;
    return Material(
      color: AppColors.soft(Color(0xFFFFF4F2)),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        key: const Key('fuel-alerts'),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: _openFuelAlerts,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: attRed.withValues(alpha: .35), width: 1.3),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.local_gas_station_rounded, color: attRed),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'گازی نائاسایی • ${a.length}',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: attRed),
                    ),
                  ),
                  Text('٣٠ ڕۆژی ڕابردوو', style: TextStyle(color: _muted, fontSize: AppText.sm)),
                ],
              ),
              const SizedBox(height: 8),
              for (final x in a.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '${x.at.day}/${x.at.month} • ${x.vehicle} • ${storeQty(x.liters)} لیتر • ${x.title}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.md),
                  ),
                ),
              if (a.length > 3)
                Text('+ ${a.length - 3} ی تر • هەمووی ببینە', style: const TextStyle(color: attRed, fontSize: AppText.sm)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _reportBanner() {
    Widget btn(ReportSpan s, String t) => Expanded(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: OutlinedButton(
          key: Key('banner-${s.name}'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withValues(alpha: .28)),
            padding: const EdgeInsets.symmetric(vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
          ),
          onPressed: () => _reports(s),
          child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('store-report-banner'),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: _reports,
        child: Ink(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF123F2F), Color(0xFF235E45)]),
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: _gold.withValues(alpha: .18), borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Icon(Icons.insights_rounded, color: _gold),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ڕاپۆرت و چارت',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg),
                        ),
                        Text(
                          'کێ چی بردووە، گازی ئۆتۆمبێل و شۆفێر، وەرشە',
                          style: TextStyle(color: Colors.white70, fontSize: AppText.sm),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white70),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  btn(ReportSpan.week, 'ئەم هەفتەیە'),
                  btn(ReportSpan.month, 'ئەم مانگە'),
                  btn(ReportSpan.year, 'ئەمساڵ'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyStore() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: _gold.withValues(alpha: .55), width: 1.4),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(color: _gold.withValues(alpha: .16), borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Icon(Icons.move_to_inbox_rounded, color: _fuelC, size: 30),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('مەخزەن هێشتا بەتاڵە', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
              const SizedBox(height: 6),
              Text(
                'هەر کاتێک گاز یان کەرەستە هات، بە «هاتن» داخلی بکە و نرخەکەشی بنووسە. '
                'دوای ئەوە دەتوانیت بە سکانی QR بیدەیت بە کرێکار یان ئۆتۆمبێل، و بڕی ماوە خۆی دەژمێردرێت.',
                style: TextStyle(color: _muted, height: 1.6, fontSize: AppText.md),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const Key('store-first-in'),
                style: FilledButton.styleFrom(
                  backgroundColor: _deep,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                ),
                onPressed: () => _receive(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('یەکەم هاتن تۆمار بکە', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _panel({required String title, required List<Widget> children, Widget? trailing}) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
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
        const SizedBox(height: 10),
        ...children,
      ],
    ),
  );

  /// ئامرازەکانی تر: هەم لە دوگمەی «ئامرازەکان» ی سەرەوە، هەم لە پانێڵی شاشەی پان
  List<(String, IconData, String)> _tools() => [
    ('item', Icons.add_box_rounded, 'کەرەستەی نوێ'),
    ('counts', Icons.fact_check_rounded, 'مێژووی ژماردنەکان'),
    if (widget.admin) ('fuel', Icons.local_gas_station_rounded, 'گازی نائاسایی'),
    ('reload', Icons.refresh_rounded, 'نوێکردنەوە'),
  ];

  void _runTool(String v) => switch (v) {
    'item' => _itemEdit(),
    'counts' => _openCounts(),
    'fuel' => _openFuelAlerts(),
    _ => _load(),
  };

  /// ئامرازەکان وەک دوگمەی دیار لە شاشەی پان (نەک لە لیستێکی شاراوەدا)
  Widget _toolsPanel() => _panel(
    title: 'ئامرازەکان',
    children: [
      for (final t in _tools().where((t) => t.$1 != 'item'))
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: AppColors.wash,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: InkWell(
              key: Key('store-tool-${t.$1}'),
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: () => _runTool(t.$1),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(children: [
                  Icon(t.$2, color: _deep, size: 22),
                  const SizedBox(width: 12),
                  Expanded(child: Text(t.$3, style: const TextStyle(fontWeight: FontWeight.w700))),
                  Icon(Icons.chevron_right_rounded, color: _muted),
                ]),
              ),
            ),
          ),
        ),
    ],
  );

  /// کارە خێراکان (تەنها لە شاشەی پان)
  Widget _actionsPanel() => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      gradient: LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [Color(0xFF06221A), _deep, AppColors.emblemMid],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'کارە خێراکان',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg),
        ),
        const SizedBox(height: 4),
        const Text(
          'دان بە سکانی QR ـی باجی کرێکار یان ستیکەری ئۆتۆمبێل',
          style: TextStyle(color: Colors.white70, fontSize: AppText.sm, height: 1.5),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 56,
          child: FilledButton.icon(
            key: const Key('store-give'),
            style: FilledButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: const Color(0xFF1B1405),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
            ),
            onPressed: () => _issue(),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('دان', style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900)),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _ghost(Icons.move_to_inbox_rounded, 'هاتن', () => _receive(), key: const Key('store-receive')),
            ),
            const SizedBox(width: 10),
            Expanded(child: _ghost(Icons.add_box_outlined, 'کەرەستە', () => _itemEdit())),
          ],
        ),
        const SizedBox(height: 10),
        _ghost(Icons.groups_rounded, 'بە کۆمەڵ بۆ چاودێر', _lots, key: const Key('store-lots')),
      ],
    ),
  );

  Future<void> _lots() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => StoreLotsScreen(keeper: true, items: _items ?? const []),
    ));
    if (mounted) _load();
  }

  Widget _ghost(IconData icon, String label, VoidCallback onTap, {Key? key}) => SizedBox(
    height: 48,
    child: OutlinedButton.icon(
      key: key,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Colors.white38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
    ),
  );

  /// کەرەستە کەم و نەماوەکان
  Widget _needsPanel() {
    final list = _items!.where((i) => _needs(i) || (!i.fuel && i.inQty > 0 && i.buySuggestion != null)).toList();
    if (list.isEmpty) {
      return _panel(
        title: 'پێویستی بە هاتنە',
        children: [
          Row(
            children: [
              Icon(Icons.check_circle_rounded, color: AppColors.present, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text('هیچ کەرەستەیەک کەم نییە', style: TextStyle(color: _muted)),
              ),
            ],
          ),
        ],
      );
    }
    return _panel(
      title: 'پێویستی بە هاتنە',
      trailing: _Badge('${list.length}', attRed),
      children: [
        for (final i in list)
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => _receive(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              child: Row(
                children: [
                  Icon(_itemIcon(i), size: 20, color: i.onHand <= 0 ? attRed : _fuelC),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        if (i.buySuggestion != null)
                          Text(
                            'پێشنیار: ${storeQty(i.buySuggestion!)} ${i.unit} بکڕە'
                            '${i.avgMonth > 0 ? ' • مانگانە ≈ ${storeQty(i.avgMonth)}' : ''}',
                            style: TextStyle(color: _muted, fontSize: AppText.sm),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    '${storeQty(i.onHand)} ${i.unit}',
                    style: TextStyle(color: i.onHand <= 0 ? attRed : _fuelC, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.add_circle_outline_rounded, size: 18, color: _muted),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// دوایین جوڵەکان
  Widget _recent(int n) {
    final list = (_moves ?? const <StoreMove>[]).where((m) => !_isFuelMove(m)).take(n).toList();
    return Builder(
      builder: (ctx) => _panel(
        title: 'دوایین جوڵەکان',
        trailing: list.isEmpty
            ? null
            : TextButton(onPressed: () => DefaultTabController.of(ctx).animateTo(1), child: const Text('هەمووی')),
        children: list.isEmpty
            ? [Text('هێشتا هیچ جوڵەیەک نییە', style: TextStyle(color: _muted))]
            : [for (final m in list) MoveTile(m: m, compact: true)],
      ),
    );
  }

  // ── ئۆتۆمبێل ──
  Widget _vehicleTab() {
    final list = _vehicles!;
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(30),
          child: Text(
            'هیچ ئۆتۆمبێلێک نییە. ئەدمین لە بەشی «سەیارەکان» زیادیان دەکات.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted),
          ),
        ),
      );
    }
    return _wrap(
      ListView.separated(
        padding: const EdgeInsets.only(top: 14, bottom: 24),
        itemCount: list.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, j) => j == 0
            ? Container(
                key: const Key('store-fuel-hint'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(children: [
                  Icon(Icons.local_gas_station_rounded, color: _deep),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'تەنها گازدان بە ئۆتۆمبێلەکان لێرەیە: لیتر و کیلۆمەتر. '
                      'بەڵگەنامە، شۆفێر و ستیکەری QR لە بەشی «سەیارەکان» و «ڕاپۆرتەکان» ن.',
                      style: TextStyle(fontSize: AppText.sm, height: 1.5, color: _deep),
                    ),
                  ),
                ]),
              )
            : j == 1
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_fuelAlerts.isNotEmpty) ...[_fuelAlertCard(), const SizedBox(height: 12)],
                      for (final f in _items!.where((i) => i.fuel && i.active)) ...[
                        LayoutBuilder(
                          builder: (_, c) => _FuelHero(
                            item: f,
                            wide: c.maxWidth >= 760,
                            onTap: () => _itemMenu(f),
                            onGive: () => _issue(item: f),
                            onReceive: () => _receive(f),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _quotaButton(list),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('fuel-report'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.deepText,
                          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
                          side: BorderSide(color: _line),
                          backgroundColor: AppColors.surface,
                          alignment: AlignmentDirectional.centerStart,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                        ),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const FuelReportScreen()),
                        ),
                        icon: Icon(Icons.insights_rounded, color: _fuelC),
                        label: const Text(
                          'ڕاپۆرتی گاز: هەر ئۆتۆمبێل و شۆفێرێک، بەراورد و PDF',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _vehicleCard(list[0]),
                    ],
                  )
                : _vehicleCard(list[j - 1]),
      ),
    );
  }

  Widget _quotaButton(List<StoreVehicle> list) {
    final set = list.where((v) => v.fuelQuota != null).toList();
    final need = set.fold<num>(0, (a, v) => a + v.fuelQuota!);
    final over = set.where((v) => v.fuelLeft! < 0).length;
    return OutlinedButton.icon(
      key: const Key('fuel-quota'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.deepText,
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
        side: BorderSide(color: _line),
        backgroundColor: AppColors.surface,
        alignment: AlignmentDirectional.centerStart,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
      ),
      onPressed: () async {
        final ok = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (_) => FuelQuotaScreen(vehicles: list)),
        );
        if (ok == true) _load();
      },
      icon: Icon(Icons.tune_rounded, color: _fuelC),
      label: Text(
        set.isEmpty
            ? 'گازی پێویستی مانگانەی هەر ئۆتۆمبێلێک دیاری بکە'
            : 'گازی پێویستی مانگانە: ${storeQty(need)} لیتر بۆ ${set.length} ئۆتۆمبێل'
                '${over > 0 ? ' • $over زیاتری وەرگرتووە' : ''}',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _vehicleCard(StoreVehicle v) => _VehicleCard(
        v: v,
        onKm: () => _odometer(v),
        onHistory: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => StoreHistoryPage(
              title: v.label,
              loader: () => StoreService.history(vehicle: v.id),
            ),
          ),
        ),
      );

  // ── PDFی دەفتەری مەخزەن ──
  bool _ledgerBusy = false;

  Future<void> _ledgerPdf() async {
    final now = DateTime.now();
    DateTime m(int back) => DateTime(now.year, now.month - back, 1);
    String name(DateTime d) => '${kuMonths[d.month - 1]} ${d.year}';
    final pick = await attPickSheet<int>(
      context,
      title: 'PDFی هاتن و دان',
      icon: Icons.picture_as_pdf_rounded,
      options: [
        (0, name(m(0)), 'ئەم مانگە تا ئەمڕۆ'),
        (1, name(m(1)), 'مانگی پێشوو'),
        (2, name(m(2)), null),
        (3, name(m(3)), null),
        (100, 'ساڵی ${now.year}', null),
        (-1, 'هەموو مێژوو', 'لە یەکەم ڕۆژەوە تا ئێستا'),
      ],
    );
    if (pick == null || !mounted) return;
    DateTime? from, to;
    if (pick == 100) {
      from = DateTime(now.year, 1, 1);
      to = DateTime(now.year, 12, 31);
    } else if (pick >= 0) {
      from = m(pick);
      to = DateTime(from.year, from.month + 1, 0);
    }
    setState(() => _ledgerBusy = true);
    try {
      final l = await StoreLedger.load(from, to);
      await StoreLedgerPdf.share(l);
      if (mounted) {
        attSnack(
          context,
          l.allOk ? 'PDF ئامادەیە • هاتن و دان ڕێکن ✅' : 'PDF ئامادەیە • ${l.items.where((i) => !i.ok).length} کاڵا جیاوازی هەیە',
          ok: l.allOk,
        );
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _ledgerBusy = false);
    }
  }

  // ── مێژوو ──
  Widget _historyTab() {
    final list = [for (final m in _moves!) if (_isFuelMove(m) == _histFuel) m];
    return _wrap(
      ListView.builder(
        padding: const EdgeInsets.only(top: 10, bottom: 24),
        itemCount: list.length + (list.isEmpty ? 2 : 1),
        itemBuilder: (_, i) => i == 0
            ? Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.deepText,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        side: BorderSide(color: _line),
                        backgroundColor: AppColors.surface,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                      ),
                      onPressed: _reports,
                      icon: const Icon(Icons.insights_rounded),
                      label: const Text(
                        'ڕاپۆرت بە هەفتە، مانگ و ساڵ: کێ چی بردووە',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      key: const Key('ledger-pdf'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.deepText,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        side: BorderSide(color: _line),
                        backgroundColor: AppColors.surface,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                      ),
                      onPressed: _ledgerBusy ? null : _ledgerPdf,
                      icon: _ledgerBusy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.picture_as_pdf_rounded),
                      label: const Text(
                        'PDFی هاتن و دان + بەراورد',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              )
            : list.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(30),
                    child: Text(
                      _histFuel
                          ? 'هێشتا گاز نەدراوە.'
                          : 'هێشتا هیچ جوڵەیەک نییە. بە «هاتن» کەرەستە داخلی مەخزەن بکە.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted),
                    ),
                  )
                : MoveTile(
                    m: list[i - 1],
                    onReturn: list[i - 1].returnable ? () => _giveBack(list[i - 1]) : null,
                  ),
      ),
    );
  }
}

// ═════════════════════════ بەشەکان ═════════════════════════

enum _Stock { ok, low, out, never, off }

IconData _itemIcon(StoreItem i) => storeItemIcon(i.name, fuel: i.fuel);

/// ئایکۆنی کەرەستە بەپێی ناوەکەی
IconData storeItemIcon(String n, {bool fuel = false}) {
  bool has(List<String> w) => w.any(n.contains);
  if (fuel) return Icons.local_gas_station_rounded;
  if (has(['گسک', 'گەسک', 'سکە'])) return Icons.cleaning_services_rounded;
  if (has(['جزمە', 'پێڵاو', 'چەکمە'])) return Icons.hiking_rounded;
  if (has(['بێڵ', 'خاکەناس', 'پاچ'])) return Icons.agriculture_rounded;
  if (has(['حاو', 'سەتڵ', 'تەنەکە', 'زبڵدان'])) return Icons.delete_rounded;
  if (has(['کیس', 'نایلۆن'])) return Icons.shopping_bag_rounded;
  if (has(['دەستکێش', 'لەپک'])) return Icons.back_hand_rounded;
  if (has(['جل', 'هێلەک', 'جاکێت', 'سەدری', 'کڵاو', 'یونیفۆرم'])) return Icons.checkroom_rounded;
  if (has(['مەتەر', 'ئاو', 'بوتڵ'])) return Icons.water_drop_rounded;
  if (has(['زەیت', 'دۆن'])) return Icons.oil_barrel_rounded;
  if (has(['فلتەر'])) return Icons.filter_alt_rounded;
  if (has(['تایە', 'تایر', 'لاستیک'])) return Icons.tire_repair_rounded;
  if (has(['ماسک', 'دەمامک'])) return Icons.masks_rounded;
  return Icons.inventory_2_rounded;
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.icon, this.label, this.value, this.color, {this.note, this.onTap});
  final IconData icon;
  final String label, value;
  final Color color;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(AppRadius.xl),
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      onTap: onTap,
      child: Container(
        height: 116,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: _line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Icon(icon, color: color, size: 19),
                ),
                const SizedBox(width: 8),
                // ناونیشانەکە بە تەواوی (دوو دێڕ ئەگەر پێویست بوو)
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    style: TextStyle(color: _muted, fontSize: AppText.sm, height: 1.25, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      value,
                      style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.h1, fontWeight: FontWeight.w800, color: color),
                    ),
                  ),
                ),
                if (note != null) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 2,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        note!,
                        maxLines: 2,
                        style: TextStyle(color: _muted, fontSize: AppText.xs, height: 1.2),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _FuelHero extends StatelessWidget {
  const _FuelHero({
    required this.item,
    required this.wide,
    required this.onTap,
    required this.onGive,
    required this.onReceive,
  });
  final StoreItem item;
  final bool wide;
  final VoidCallback onTap, onGive, onReceive;

  @override
  Widget build(BuildContext context) {
    final never = item.inQty <= 0 && item.onHand <= 0;
    final cap = item.inQty <= 0 ? 0.0 : (item.onHand / item.inQty).clamp(0, 1).toDouble();
    final pct = (cap * 100).round();
    final barColor = item.low ? attRed : _gold;

    final tank = SizedBox(
      width: 64,
      height: 132,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .05),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: Colors.white30, width: 1.4),
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                heightFactor: cap == 0 ? .03 : cap,
                widthFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [barColor.withValues(alpha: .75), barColor],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Center(
              child: Text(
                never ? '—' : '$pct٪',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg),
              ),
            ),
          ),
        ],
      ),
    );

    Widget stat(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: AppText.sm)),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.lg),
        ),
      ],
    );

    final stats = [
      stat('ئەم مانگە دراوە', '${storeQty(item.monthOut)} ${item.unit}'),
      stat('نرخی ${item.unit}', item.avgPrice == null ? 'نەنووسراوە' : '${storeQty(item.avgPrice!)} دینار'),
      stat('کۆی هاتوو', '${storeQty(item.inQty)} ${item.unit}'),
    ];

    final buttons = [
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: _gold,
          foregroundColor: const Color(0xFF1B1405),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
          padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 10, vertical: 14),
        ),
        onPressed: onGive,
        icon: const Icon(Icons.local_gas_station_rounded, size: 20),
        label: const Text('گاز بدە', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: Colors.white38),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
          padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 10, vertical: 14),
        ),
        onPressed: onReceive,
        icon: const Icon(Icons.move_to_inbox_rounded, size: 20),
        label: const Text('هاتنی گاز', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
    ];

    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.local_gas_station_rounded, color: _gold, size: 20),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                item.name,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.lg),
              ),
            ),
            const SizedBox(width: 8),
            if (never || item.onHand <= 0 || item.low)
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: never
                      ? const _Badge('هێشتا نەهاتووە', Colors.white24)
                      : item.onHand <= 0
                          ? const _Badge('نەماوە', attRed)
                          : const _Badge('کەمە', attRed),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: storeQty(item.onHand),
                style: TextStyle(
                  fontFamily: AppTheme.display,
                  fontSize: 46,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1.15,
                ),
              ),
              TextSpan(
                text: '  ${item.unit} ماوە',
                style: const TextStyle(color: Colors.white70, fontSize: AppText.lg),
              ),
            ],
          ),
        ),
        if (never)
          const Text(
            'یەکەم جار کە گاز هات، بە «هاتنی گاز» داخلی بکە.',
            style: TextStyle(color: Colors.white70, fontSize: AppText.sm),
          ),
      ],
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [Color(0xFF06221A), _deep, AppColors.emblemMid],
            ),
            boxShadow: const [BoxShadow(color: Color(0x33062218), blurRadius: 24, offset: Offset(0, 10))],
          ),
          child: wide
              ? Row(
                  children: [
                    tank,
                    const SizedBox(width: 22),
                    Expanded(flex: 5, child: head),
                    Container(
                      width: 1,
                      height: 110,
                      color: Colors.white12,
                      margin: const EdgeInsets.symmetric(horizontal: 22),
                    ),
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [for (final s in stats) Expanded(child: s)]),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              if (!never) ...[Expanded(child: buttons[0]), const SizedBox(width: 10)],
                              Expanded(child: buttons[1]),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        tank,
                        const SizedBox(width: 18),
                        Expanded(child: head),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(children: [for (final s in stats) Expanded(child: s)]),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        if (!never) ...[Expanded(child: buttons[0]), const SizedBox(width: 10)],
                        Expanded(child: buttons[1]),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color, {this.fg = Colors.white});
  final String text;
  final Color color;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppRadius.xl)),
    child: Text(
      text,
      style: TextStyle(color: fg, fontSize: AppText.xs, fontWeight: FontWeight.w800),
    ),
  );
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.state, required this.onTap});
  final StoreItem item;
  final _Stock state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (Color tone, String? badge) = switch (state) {
      _Stock.out => (attRed, 'نەماوە'),
      _Stock.low => (_fuelC, 'کەمە'),
      _Stock.never => (_muted, 'هێشتا نەهاتووە'),
      _Stock.off => (_muted, 'ناچالاک'),
      _Stock.ok => (AppColors.present, null),
    };
    final ref = item.minQty > 0 ? (item.minQty * 3).toDouble() : item.inQty.toDouble();
    final level = ref <= 0 ? 0.0 : (item.onHand / ref).clamp(0, 1).toDouble();
    final quiet = state == _Stock.never || state == _Stock.off;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: state == _Stock.out || state == _Stock.low ? tone.withValues(alpha: .45) : _line),
          ),
          child: Opacity(
            opacity: state == _Stock.off ? .5 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: (quiet ? _muted : AppColors.brand).withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(_itemIcon(item), size: 20, color: quiet ? _muted : AppColors.brand),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: storeQty(item.onHand),
                              style: TextStyle(
                                fontFamily: AppTheme.display,
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                color: state == _Stock.out
                                    ? attRed
                                    : quiet
                                    ? _muted
                                    : AppColors.ink,
                              ),
                            ),
                            TextSpan(
                              text: '  ${item.unit}',
                              style: TextStyle(color: _muted, fontSize: AppText.sm),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (badge != null)
                      Flexible(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerEnd,
                            child: quiet ? _Badge(badge, AppColors.wash, fg: _muted) : _Badge(badge, tone),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: quiet ? 0 : level,
                    minHeight: 5,
                    backgroundColor: AppColors.wash,
                    color: tone,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    'ئەم مانگە دراوە: ${storeQty(item.monthOut)}',
                    if (item.held > 0) 'لای چاودێر: ${storeQty(item.held)}',
                    if (item.minQty > 0) 'کەمترین: ${storeQty(item.minQty)}',
                  ].join('  •  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _muted, fontSize: AppText.xs),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// گازی ئەم مانگە بەراورد بە پێویستی مانگانە
class _QuotaBar extends StatelessWidget {
  const _QuotaBar({required this.given, required this.quota});
  final num given, quota;

  @override
  Widget build(BuildContext context) {
    final over = given > quota;
    final c = over ? attRed : (quota > 0 && given / quota >= .85 ? _gold : AppColors.present);
    final left = quota - given;
    return Column(
      key: const Key('fuel-quota-bar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'پێویستی مانگ: ${storeQty(given)} لە ${storeQty(quota)} لیتر',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm),
              ),
            ),
            Text(
              over ? '${storeQty(-left)} لیتر زیاتر' : 'ماوە ${storeQty(left)}',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: c),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            minHeight: 7,
            value: quota <= 0 ? 1 : (given / quota).clamp(0, 1).toDouble(),
            backgroundColor: AppColors.wash,
            color: c,
          ),
        ),
      ],
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.v, required this.onKm, required this.onHistory});
  final StoreVehicle v;
  final VoidCallback onKm, onHistory;

  @override
  Widget build(BuildContext context) {
    final p100 = v.per100;
    Widget stat(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: AppText.xs, color: _muted)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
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
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: Icon(Icons.local_shipping_rounded, color: AppColors.brand),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                    Text(
                      v.driver == null ? 'شۆفێری بۆ دانەنراوە' : 'شۆفێر: ${v.driver}',
                      style: TextStyle(fontSize: AppText.sm, color: v.driver == null ? attRed : _muted),
                    ),
                  ],
                ),
              ),
              IconButton(tooltip: 'مێژوو', onPressed: onHistory, icon: const Icon(Icons.history_rounded)),
            ],
          ),
          const SizedBox(height: 14),
          // کیلۆمەتر
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: onKm,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: Row(
                children: [
                  Icon(Icons.speed_rounded, color: _gold),
                  const SizedBox(width: 10),
                  Expanded(
                    child: v.odometer == null
                        ? const Text(
                            'کیلۆمەتر دانەنراوە: دەستی لێبدە و بینووسە',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          )
                        : Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: storeQty(v.odometer!),
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontFamily: AppTheme.display,
                                    fontSize: AppText.h2,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.5,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                                const TextSpan(
                                  text: '  کم',
                                  style: TextStyle(color: Colors.white70),
                                ),
                              ],
                            ),
                          ),
                  ),
                  const Icon(Icons.edit_rounded, color: Colors.white54, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              stat('ئەم مانگە ڕۆیشتووە', '${storeQty(v.kmMonth.round())} کم'),
              stat('گازی ئەم مانگە', '${storeQty(v.fuelMonth)} لیتر'),
              stat('بۆ هەر ١٠٠ کم', p100 == null ? '—' : '${p100.toStringAsFixed(1)} لیتر'),
            ],
          ),
          if (v.fuelQuota case final q?) ...[
            const SizedBox(height: 12),
            _QuotaBar(given: v.fuelMonth, quota: q),
          ],
          if (v.lastFuelAt != null) ...[
            const SizedBox(height: 8),
            Text(
              'دوایین گاز: ${storeQty(v.lastFuel ?? 0)} لیتر، ${_ago(v.lastFuelAt)}',
              style: TextStyle(fontSize: AppText.sm, color: _muted),
            ),
          ],
        ],
      ),
    );
  }
}

/// ڕیزێکی مێژوو
class MoveTile extends StatelessWidget {
  const MoveTile({super.key, required this.m, this.onReturn, this.compact = false});
  final StoreMove m;
  final VoidCallback? onReturn;

  /// بۆ لیستی بچووکی «دوایین جوڵەکان»
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (icon, color, sign, verb) = switch (m.kind) {
      'in' => (Icons.move_to_inbox_rounded, AppColors.present, '+', 'هات بۆ مەخزەن'),
      'return' => (Icons.assignment_return_rounded, attBlue, '+', 'گەڕایەوە لە ${m.worker ?? ''}'),
      'adjust' => (Icons.fact_check_rounded, _muted, m.qty > 0 ? '+' : '', 'ژماردن'),
      'lot' => (Icons.groups_rounded, _fuelC, '−', 'درا بە ${m.worker ?? ''} بۆ دابەشکردن'),
      _ => (
        m.vehicleId != null ? Icons.local_shipping_rounded : Icons.person_rounded,
        _fuelC,
        '−',
        'درا بە ${m.vehicle ?? m.worker ?? ''}',
      ),
    };
    return Container(
      margin: EdgeInsets.only(bottom: compact ? 6 : 8),
      padding: compact ? const EdgeInsets.fromLTRB(10, 8, 10, 8) : const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: compact ? AppColors.wash : AppColors.surface,
        borderRadius: BorderRadius.circular(compact ? 14 : 16),
        border: compact ? null : Border.all(color: _line),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: color.withValues(alpha: .12), shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${m.item}  •  $verb',
                  maxLines: 2,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md),
                ),
                Text(
                  [
                    storeDate(m.at),
                    if (m.odometer != null) '${storeQty(m.odometer!)} کم',
                    if (m.cost != null) '${storeQty(m.cost!)} دینار',
                    if (m.by.isNotEmpty) m.by,
                    if (m.note.isNotEmpty && m.kind != 'lot') m.note,
                    if (m.returned) 'گەڕاوەتەوە',
                  ].join('  •  '),
                  style: TextStyle(fontSize: AppText.xs, color: _muted),
                ),
                if (m.closed != null || m.replaced != null || m.scanned == false || const {'pending', 'yes', 'no'}.contains(m.confirm))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (m.closed != null)
                          _Tag('${storeReasons[m.closed] ?? m.closed} • گۆڕدرایەوە', attRed),
                        if (m.replaced != null)
                          _Tag('لە جیاتی کۆنەکە (${storeReasons[m.replaced] ?? m.replaced})', attBlue),
                        if (m.scanned == false) _Tag('بێ سکان', attOrange),
                        if (m.confirm == 'pending') _Tag('چاوەڕێی پشتڕاستکردنەوە', AppColors.muted),
                        if (m.confirm == 'yes') _Tag('✓ وەرگر پشتڕاستی کردەوە', AppColors.present),
                        if (m.confirm == 'no')
                          _Tag('✗ وەرگر دەڵێت وەرینەگرتووە${(m.confirmNote ?? '').isEmpty ? '' : ': ${m.confirmNote}'}', attRed),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$sign${storeQty(m.qty.abs())}',
                textDirection: TextDirection.ltr,
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: color),
              ),
              Text(m.unit, style: TextStyle(fontSize: AppText.xs, color: _muted)),
              if (onReturn != null)
                TextButton(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                  onPressed: onReturn,
                  child: const Text('گەڕایەوە', style: TextStyle(fontSize: AppText.sm)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.sm)),
    child: Text(text, style: TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w800, color: color)),
  );
}

class StoreHistoryPage extends StatelessWidget {
  const StoreHistoryPage({super.key, required this.title, required this.loader});
  final String title;
  final Future<List<StoreMove>> Function() loader;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(backgroundColor: _deep, foregroundColor: Colors.white, title: Text(title)),
      body: FutureBuilder<List<StoreMove>>(
        future: loader(),
        builder: (_, s) {
          if (s.hasError) return Center(child: Text(friendlyError(s.error!)));
          final l = s.data;
          if (l == null) return const Center(child: CircularProgressIndicator());
          if (l.isEmpty) {
            return Center(
              child: Text('هیچ جوڵەیەک نییە', style: TextStyle(color: _muted)),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [for (final m in l) MoveTile(m: m)],
          );
        },
      ),
    ),
  );
}

/// گازی نائاسایی: دوو جار لە ڕۆژێکدا، دووبارە دوای کیلۆمەترێکی کەم، یان مەسرەفی زۆر
class FuelAlertsPage extends StatelessWidget {
  const FuelAlertsPage({super.key, required this.alerts});
  final List<FuelAlert> alerts;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(backgroundColor: _deep, foregroundColor: Colors.white, title: const Text('گازی نائاسایی')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: _line),
            ),
            child: Text(
              'ئەمانە بە خۆکاری دۆزراونەتەوە: گاز دوو جار لە یەک ڕۆژدا، گازی نوێ دوای کەمتر لە ٢٠ کم، '
              'یان مەسرەفێک کە زیاتر لە ٤٠٪ لە ئاستی ئاسایی هەمان ئۆتۆمبێل زیاترە. هەموویان مانای دزی نییە؛ '
              'بەڵام شایەنی پرسیارن. ئەم لیستە تەنها ئەدمین دەیبینێت.',
              style: TextStyle(color: _muted, height: 1.6, fontSize: AppText.sm),
            ),
          ),
          if (alerts.isEmpty)
            Padding(
              padding: EdgeInsets.all(30),
              child: Text('هیچ گازێکی نائاسایی نییە ✅', textAlign: TextAlign.center, style: TextStyle(color: _muted)),
            ),
          for (final a in alerts)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: attRed.withValues(alpha: .3)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: attRed.withValues(alpha: .1),
                    child: Icon(
                      switch (a.kind) {
                        'twice' => Icons.content_copy_rounded,
                        'short' => Icons.route_rounded,
                        _ => Icons.trending_up_rounded,
                      },
                      color: attRed,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.vehicle, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                        Text(a.title, style: const TextStyle(color: attRed, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(
                          [
                            '${a.at.day}/${a.at.month}/${a.at.year} '
                                '${a.at.hour}:${a.at.minute.toString().padLeft(2, '0')}',
                            '${storeQty(a.liters)} لیتر',
                            if (a.by.isNotEmpty) 'دەری کرد: ${a.by}',
                          ].join('  •  '),
                          style: TextStyle(color: _muted, fontSize: AppText.sm),
                        ),
                        Text(a.detail, style: TextStyle(color: _muted, fontSize: AppText.sm)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// مێژووی ژماردنەکان: ژمارەی سیستەم، ژمارەی ڕاستەقینە و جیاوازی
class StoreCountsPage extends StatelessWidget {
  const StoreCountsPage({super.key, required this.title, this.item, this.loader});
  final String title;
  final int? item;
  final Future<List<StoreCount>> Function()? loader;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(backgroundColor: _deep, foregroundColor: Colors.white, title: Text(title)),
      body: FutureBuilder<List<StoreCount>>(
        future: (loader ?? () => StoreService.counts(item: item))(),
        builder: (_, s) {
          if (s.hasError) return Center(child: Text(friendlyError(s.error!)));
          final l = s.data;
          if (l == null) return const Center(child: CircularProgressIndicator());
          if (l.isEmpty) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(30),
                child: Text(
                  'هێشتا هیچ جیاوازییەک لە ژماردندا نەبووە.\nلە سەر کەرەستەیەک «ژماردن» دابگرە و ژمارەی ڕاستەقینە بنووسە.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, height: 1.6),
                ),
              ),
            );
          }
          final lost = l.where((c) => c.diff < 0 && c.value != null).fold<num>(0, (a, c) => a - c.value!);
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (lost > 0)
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.soft(Color(0xFFFFF4F2)),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: attRed.withValues(alpha: .3)),
                  ),
                  child: Text(
                    'کۆی کەمبوونی ئەم لیستە: ≈ ${storeQty(lost)} دینار',
                    style: const TextStyle(color: attRed, fontWeight: FontWeight.w900),
                  ),
                ),
              for (final c in l)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: _line),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.item, style: const TextStyle(fontWeight: FontWeight.w900)),
                            Text(
                              'سیستەم ${storeQty(c.expected)} • ژمێردرا ${storeQty(c.counted)} ${c.unit}',
                              style: TextStyle(color: _muted, fontSize: AppText.sm),
                            ),
                            Text(
                              '${c.at.day}/${c.at.month}/${c.at.year}${c.by.isEmpty ? '' : ' • ${c.by}'}',
                              style: TextStyle(color: _muted, fontSize: AppText.sm),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${c.diff > 0 ? '+' : '-'}${storeQty(c.diff.abs())} ${c.unit}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: AppText.lg,
                              color: c.diff < 0 ? attRed : AppColors.present,
                            ),
                          ),
                          if (c.value != null && c.value != 0)
                            Text('${storeQty(c.value!.abs())} دینار', style: TextStyle(color: _muted, fontSize: AppText.sm)),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

/// شێوەی هاوبەشی پەنجەرەی خوارەوە
class StoreSheet extends StatelessWidget {
  const StoreSheet({
    super.key,
    required this.title,
    this.children = const [],
    this.busy = false,
    this.subtitle,
    this.icon,
    this.footer,
    this.maxWidth = 600,
    this.body,
  });
  final String title;
  final List<Widget> children;
  final bool busy;

  /// دێڕی بچووکی ژێر ناونیشان
  final String? subtitle;
  final IconData? icon;

  /// دوگمەکانی خوارەوە: هەمیشە دیارن (لەگەڵ scroll ناڕۆن)
  final Widget? footer;
  final double maxWidth;

  /// لە جیاتی [children]: ناوەڕۆکی تایبەت (بۆ نموونە دوو ستوون لە کۆمپیوتەر)
  final Widget? body;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: MediaQuery.sizeOf(context).height * .94),
            child: Material(
              color: AppColors.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!AppSheetScope.isDialog(context))
                    Container(
                      color: AppColors.mint,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        width: 46,
                        height: 5,
                        decoration: BoxDecoration(color: AppColors.outlineStrong, borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 12, 14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [AppColors.mint, AppColors.surface],
                      ),
                    ),
                    child: Row(children: [
                      if (icon != null) ...[
                        Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: AppColors.gradient,
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: AppColors.softShadow,
                          ),
                          child: Icon(icon, color: Colors.white, size: 26),
                        ),
                        const SizedBox(width: 14),
                      ],
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
                          if (subtitle != null)
                            Text(subtitle!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: _muted, fontWeight: FontWeight.w700, fontSize: AppText.sm)),
                        ]),
                      ),
                      IconButton(
                        tooltip: 'داخستن',
                        style: IconButton.styleFrom(backgroundColor: AppColors.surface, foregroundColor: AppColors.muted),
                        onPressed: busy ? null : () => Navigator.maybePop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ]),
                  ),
                  Flexible(
                    child: body ??
                        SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: children,
                          ),
                        ),
                  ),
                  if (footer != null)
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        border: Border(top: BorderSide(color: AppColors.line)),
                      ),
                      child: SafeArea(top: false, child: footer!),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// دوگمەی سەرەکیی خوارەوەی پەنجەرەکانی مەخزەن
Widget storeMainButton({
  required String label,
  required VoidCallback? onPressed,
  IconData icon = Icons.check_rounded,
  bool busy = false,
  Key? key,
}) =>
    SizedBox(
      height: 54,
      child: FilledButton.icon(
        key: key,
        style: FilledButton.styleFrom(
          backgroundColor: _deep,
          disabledBackgroundColor: AppColors.line,
          disabledForegroundColor: AppColors.muted,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
        ),
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
            : Icon(icon),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
      ),
    );

/// خانەی نووسینی مەخزەن: هەمان شێوازی گشتیی ئەپەکە (inputDecorationTheme)
InputDecoration storeInput(String label, {String? suffix}) =>
    InputDecoration(labelText: label, counterText: '', suffixText: suffix);

/// هەڵەی ناو پەنجەرەکانی مەخزەن: هەمان پارچەی هاوبەشی «AttSheetFrame.info»
Widget storeError(String msg) => Padding(
  padding: const EdgeInsets.only(top: AppSpace.sm),
  child: AttSheetFrame.info(msg, color: AppColors.danger, icon: Icons.error_outline_rounded),
);

// ── هاتنی کەرەستە ──
class StoreReceiveSheet extends StatefulWidget {
  const StoreReceiveSheet({super.key, required this.items, this.initial, this.send});
  final List<StoreItem> items;
  final StoreItem? initial;

  /// بۆ تاقیکردنەوە: لە جیاتی ناردن بۆ سێرڤەر (کەرەستە، بڕ، نرخ، ژمارەی وەسڵ، دابینکەر، تێبینی)
  final Future<String> Function(StoreItem item, num qty, num? cost, String receipt, String supplier, String note)? send;

  @override
  State<StoreReceiveSheet> createState() => _ReceiveSheetState();
}

class _ReceiveSheetState extends State<StoreReceiveSheet> {
  late StoreItem _item = widget.initial ?? widget.items.first;
  final _qty = TextEditingController(), _cost = TextEditingController(), _note = TextEditingController();
  final _receipt = TextEditingController(), _supplier = TextEditingController();
  final List<(StoreItem, num, num?)> _lines = [];
  Uint8List? _photo;
  String? _photoPath;
  bool _photoSent = false;
  bool _busy = false;
  String? _err;
  final _qtyFocus = FocusNode();

  @override
  void dispose() {
    _qtyFocus.dispose();
    _qty.dispose();
    _cost.dispose();
    _note.dispose();
    _receipt.dispose();
    _supplier.dispose();
    super.dispose();
  }

  num? get _q {
    final q = num.tryParse(_qty.text.trim());
    return q == null || q <= 0 ? null : q;
  }

  num? get _c => num.tryParse(_cost.text.replaceAll(',', '').trim());

  /// هێڵی ئێستا دەخاتە ناو وەسڵەکە و فۆرمەکە بۆ کەرەستەی داهاتوو پاک دەکاتەوە
  void _addLine() {
    final q = _q;
    if (q == null) return setState(() => _err = 'بڕەکە بنووسە');
    setState(() {
      _lines.add((_item, q, _c));
      _qty.clear();
      _cost.clear();
      _err = null;
    });
    _qtyFocus.requestFocus();
  }

  Future<void> _pickPhoto() async {
    final src = await attPickSheet<ImageSource>(
      context,
      title: 'وێنەی وەسڵ',
      icon: Icons.document_scanner_rounded,
      options: const [
        (ImageSource.camera, 'کامێرا', 'ئێستا وێنەی وەسڵەکە بگرە'),
        (ImageSource.gallery, 'گەلەری', 'وێنەیەکی ئامادە هەڵبژێرە'),
      ],
    );
    if (src == null) return;
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 1600, imageQuality: 72);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (mounted) {
        setState(() {
        _photo = b;
        _photoPath = StoreService.receiptPath();
        _photoSent = false;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _err = friendlyError(e));
    }
  }

  Future<void> _save() async {
    // هێڵی ئێستای ناو فۆرمەکە دەچێتە لیستەکەوە، پاشان هەر هێڵێک کە نێردرا (یان چووە ڕیزی نەنێردراو)
    // یەکسەر لادەبرێت؛ بۆیە هەڵەیەک لە ناوەڕاستدا هەرگیز هێڵە نێردراوەکان دووبارە ناکاتەوە.
    if (_q != null) _addLine();
    if (_lines.isEmpty) return setState(() => _err = 'بڕەکە بنووسە');
    setState(() {
      _busy = true;
      _err = null;
    });
    final total = _lines.length;
    var queued = false;
    try {
      while (_lines.isNotEmpty) {
        final (it, q, cost) = _lines.first;
        final r = widget.send != null
            ? await widget.send!(it, q, cost, _receipt.text, _supplier.text, _note.text)
            : await StoreService.receive(
          it.id,
          q,
          cost: cost,
          note: _note.text,
          label: it.name,
          receipt: _receipt.text,
          supplier: _supplier.text,
          // وێنەکە تەنها یەک جار بار دەکرێت (لەگەڵ یەکەم هێڵ)
          photo: _photoSent ? null : _photo,
          photoPath: _photoPath,
        );
        if (!mounted) return;
        if (r != 'ok' && r != 'queued') {
          setState(() => _err = '${it.name}: ${StoreService.message(r)}');
          return;
        }
        if (r == 'queued') queued = true;
        setState(() {
          _photoSent = true;
          _lines.removeAt(0);
        });
      }
      if (queued) attSnack(context, AttendanceService.message('queued'));
      if (total > 1) attSnack(context, '$total کەرەستە تۆمار کرا لەسەر یەک وەسڵ');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _err = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// بڕی ئەم کەرەستەیە کە پێشتر خراوەتە ناو وەسڵەکە
  num _inLines(StoreItem it) => _lines.where((l) => l.$1.id == it.id).fold<num>(0, (a, l) => a + l.$2);

  num get _linesCost => _lines.fold<num>(0, (a, l) => a + (l.$3 ?? 0));

  void _pick(StoreItem it) {
    setState(() {
      _item = it;
      _err = null;
    });
    _qtyFocus.requestFocus();
  }

  /// تەنها یەک کەرەستە (وەک گاز): هەڵبژاردن پێویست نییە
  bool get _single => widget.items.length == 1;

  num get _total => _linesCost + (_q == null ? 0 : (_c ?? 0));

  @override
  Widget build(BuildContext context) {
    final wide = !_single && MediaQuery.sizeOf(context).width >= 900;
    final count = _lines.length + (_q == null ? 0 : 1);
    var step = 0;
    final picker = _single
        ? const SizedBox.shrink()
        : _step(
            ++step,
            'کام کەرەستە هات؟',
            trailing: '${widget.items.length} جۆر',
            child: StoreItemGrid(
              keyPrefix: 'receive-item',
              items: widget.items,
              selected: {_item.id},
              enabled: !_busy,
              badges: {
                for (final it in widget.items)
                  if (_inLines(it) > 0) it.id: '+${storeQty(_inLines(it))}',
              },
              onTap: _pick,
            ),
          );
    final form = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _step(
        ++step,
        'بڕی ${_item.name}',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          StoreQtyInput(
            fieldKey: const Key('receive-qty'),
            controller: _qty,
            focusNode: _qtyFocus,
            unit: _item.unit,
            label: 'بڕی هاتوو',
            autofocus: true,
            enabled: !_busy,
            quick: _item.fuel ? const [1000, 5000, 10000, 20000] : const [10, 50, 100, 500],
            onChanged: () => setState(() => _err = null),
            onSubmitted: () {
              if (_q != null) _addLine();
            },
          ),
          const SizedBox(height: AppSpace.md),
          StoreStockPreview(key: const Key('receive-preview'), item: _item, delta: _inLines(_item) + (_q ?? 0)),
        ]),
      ),
      _step(
        ++step,
        'نرخ',
        trailing: 'ئارەزوومەندانە',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            key: const Key('receive-cost'),
            controller: _cost,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900),
            onChanged: (_) => setState(() {}),
            decoration: storeInput('نرخی گشتیی ئەم بڕە').copyWith(
              prefixIcon: const Icon(Icons.payments_rounded),
              suffixIcon: _unitTag('دینار'),
              suffixIconConstraints: const BoxConstraints(),
            ),
          ),
          _priceHint(),
        ]),
      ),
      if (_err != null) storeError(_err!),
    ]);
    final receipt = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_lines.isNotEmpty) ...[const SizedBox(height: AppSpace.md), _linesBox()],
      _step(
        ++step,
        'وەسڵ و تێبینی',
        trailing: 'ئارەزوومەندانە',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _receiptBox(),
          const SizedBox(height: AppSpace.md),
          TextField(
            key: const Key('receive-note'),
            controller: _note,
            enabled: !_busy,
            maxLength: 200,
            decoration: storeInput('تێبینی')
                .copyWith(hintText: 'بۆ نموونە: لە کوێوە هات', prefixIcon: const Icon(Icons.edit_note_rounded)),
          ),
        ]),
      ),
    ]);
    const pad = EdgeInsets.fromLTRB(16, 4, 16, 16);
    return StoreSheet(
      title: _single ? 'هاتنی ${_item.name}' : 'هاتنی کەرەستە بۆ مەخزەن',
      subtitle: _single ? 'بڕ بنووسە و تۆماری بکە' : 'چەند کەرەستە دەتوانیت لە یەک وەسڵدا تۆمار بکەیت',
      icon: _single ? _itemIcon(_item) : Icons.move_to_inbox_rounded,
      busy: _busy,
      maxWidth: wide ? 1080 : 620,
      body: ColoredBox(
        color: AppColors.paper,
        child: wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  flex: 11,
                  child: SingleChildScrollView(padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 6, 16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [picker, receipt]),
                  ),
                ),
                Expanded(
                  flex: 10,
                  child: SingleChildScrollView(padding: const EdgeInsetsDirectional.fromSTEB(6, 4, 16, 16), child: form),
                ),
              ])
            : SingleChildScrollView(
                padding: pad,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [picker, form, receipt]),
              ),
      ),
      footer: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (count > 0) _summary(count),
        Row(children: [
          if (!_single) ...[
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 54,
                child: OutlinedButton.icon(
                  key: const Key('receive-add-line'),
                  onPressed: _busy || _q == null ? null : _addLine,
                  icon: const Icon(Icons.playlist_add_rounded),
                  label: const Text('کەرەستەی تر', maxLines: 1, overflow: TextOverflow.ellipsis),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
          ],
          Expanded(
            flex: 3,
            child: storeMainButton(
              key: const Key('receive-save'),
              busy: _busy,
              label: count <= 1 ? 'تۆمارکردن' : 'تۆمارکردنی $count کەرەستە',
              onPressed: count == 0 ? null : _save,
            ),
          ),
        ]),
      ]),
    );
  }

  /// کورتەی وەسڵ لەسەر دوگمەکان: چی تۆمار دەکرێت و کۆی نرخ
  Widget _summary(int count) => Padding(
        key: const Key('receive-summary'),
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Icon(Icons.receipt_long_rounded, size: 18, color: AppColors.brand),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              count == 1 && _q != null ? '${storeQty(_q!)} ${_item.unit} ${_item.name}' : '$count کەرەستە لەسەر ئەم وەسڵە',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md),
            ),
          ),
          if (_total > 0)
            Text('${storeQty(_total)} دینار',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: AppColors.brand)),
        ]),
      );

  /// هەنگاوێک: ژمارە، ناونیشان و ناوەڕۆک لەناو کارتێکدا
  Widget _step(int n, String title, {required Widget child, String? trailing}) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.mint, shape: BoxShape.circle),
              child: Text('$n', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: AppColors.brand, height: 1.2)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            ),
            if (trailing != null)
              Text(trailing, style: TextStyle(color: _muted, fontSize: AppText.sm, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 14),
          child,
        ]),
      );

  Widget _unitTag(String t) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Text(t, style: TextStyle(color: _muted, fontWeight: FontWeight.w800, fontSize: AppText.md)),
      );

  /// نرخی هەر یەکەیەک، یان پێشنیاری نرخ بەپێی کڕینەکانی پێشوو
  Widget _priceHint() {
    final q = _q, c = _c, avg = _item.avgPrice;
    String? text;
    Widget? action;
    if (q != null && c != null && c > 0) {
      text = 'هەر ${_item.unit}ێک ≈ ${storeQty((c / q).round())} دینار';
      if (avg != null && avg > 0) {
        final diff = ((c / q) - avg) / avg * 100;
        if (diff.abs() >= 15) {
          text = '$text • ${diff > 0 ? 'گرانترە' : 'هەرزانترە'} لە جاری پێشوو (${storeQty(avg.round())})';
        }
      }
    } else if (avg != null && avg > 0) {
      text = 'نرخی ناوەندی پێشوو: ${storeQty(avg.round())} دینار بۆ هەر ${_item.unit}ێک';
      if (q != null) {
        action = TextButton(
          key: const Key('receive-cost-fill'),
          onPressed: _busy ? null : () => setState(() => _cost.text = (avg * q).round().toString()),
          child: Text('= ${storeQty((avg * q).round())}'),
        );
      }
    }
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(children: [
        Icon(Icons.info_outline_rounded, size: 16, color: _muted),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: TextStyle(color: _muted, fontSize: AppText.xs, fontWeight: FontWeight.w700))),
        ?action,
      ]),
    );
  }

  /// ژمارەی وەسڵ، دابینکەر و وێنەی وەسڵ: هاوبەشن بۆ هەموو هێڵەکان
  Widget _receiptBox() => Column(
        key: const Key('receive-receipt'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (context, box) {
            final no = TextField(
              key: const Key('receive-no'),
              controller: _receipt,
              enabled: !_busy,
              maxLength: 60,
              decoration: storeInput('ژمارەی وەسڵ').copyWith(prefixIcon: const Icon(Icons.tag_rounded)),
            );
            final supplier = TextField(
              key: const Key('receive-supplier'),
              controller: _supplier,
              enabled: !_busy,
              maxLength: 120,
              decoration: storeInput('دابینکەر / کۆمپانیا').copyWith(prefixIcon: const Icon(Icons.storefront_rounded)),
            );
            // شوێنی تەسک: یەک لەژێر یەک، بۆ ئەوەی ناونیشانەکان نەبڕدرێن
            return box.maxWidth < 420
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [no, const SizedBox(height: AppSpace.md), supplier])
                : Row(children: [Expanded(child: no), const SizedBox(width: AppSpace.sm), Expanded(child: supplier)]);
          }),
          const SizedBox(height: AppSpace.md),
          if (_photo == null)
            Material(
              color: AppColors.mint.withValues(alpha: .45),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                side: BorderSide(color: AppColors.brand.withValues(alpha: .28)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('receive-photo'),
                onTap: _busy ? null : _pickPhoto,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    Icon(Icons.document_scanner_rounded, color: AppColors.brand, size: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('وێنەی وەسڵ زیاد بکە',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: AppColors.brand)),
                        Text('کامێرا یان گەلەری', style: TextStyle(color: _muted, fontSize: AppText.sm)),
                      ]),
                    ),
                    Icon(Icons.add_a_photo_rounded, color: AppColors.brand, size: 20),
                  ]),
                ),
              ),
            )
          else
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Image.memory(_photo!, width: 56, height: 56, fit: BoxFit.cover, excludeFromSemantics: true),
              ),
              const SizedBox(width: 10),
              const Expanded(child: Text('وێنەی وەسڵ ئامادەیە', style: TextStyle(fontWeight: FontWeight.w800))),
              IconButton(
                key: const Key('receive-photo-remove'),
                tooltip: 'لابردنی وێنە',
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _photo = null;
                          _photoPath = null;
                        }),
                icon: const Icon(Icons.close_rounded),
              ),
            ]),
        ],
      );

  Widget _linesBox() => Container(
        key: const Key('receive-lines'),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 8),
        decoration: BoxDecoration(
          color: AppColors.mint.withValues(alpha: .5),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.brand.withValues(alpha: .25)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.shopping_basket_rounded, size: 18, color: AppColors.brand),
            const SizedBox(width: 6),
            Expanded(
              child: Text('ناو وەسڵەکە: ${_lines.length} کەرەستە', style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
            if (_linesCost > 0)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text('${storeQty(_linesCost)} د',
                    style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.brand)),
              ),
          ]),
          const SizedBox(height: 4),
          for (final (i, (it, q, cost)) in _lines.indexed)
            Row(children: [
              Icon(_itemIcon(it), size: 18, color: AppColors.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${it.name}: ${storeQty(q)} ${it.unit}${cost == null ? '' : ' • ${storeQty(cost)} د'}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                key: Key('receive-line-remove-$i'),
                tooltip: 'لابردن',
                visualDensity: VisualDensity.compact,
                onPressed: _busy ? null : () => setState(() => _lines.removeAt(i)),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ]),
        ]),
      );
}

// ── کەرەستەی نوێ / دەستکاری ──
class _ItemSheet extends StatefulWidget {
  const _ItemSheet({this.item, required this.admin});
  final StoreItem? item;
  final bool admin;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late final _unit = TextEditingController(text: widget.item?.unit ?? 'دانە');
  late final _min = TextEditingController(
    text: widget.item == null ? '' : storeQty(widget.item!.minQty).replaceAll(',', ''),
  );
  late final _life = TextEditingController(text: widget.item?.lifeDays?.toString() ?? '');
  late bool _fuel = widget.item?.fuel ?? false;
  late bool _active = widget.item?.active ?? true;
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _min.dispose();
    _life.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final life = int.tryParse(_life.text.trim());
    if (_life.text.trim().isNotEmpty && (life == null || life < 1 || life > 3650)) {
      return setState(() => _err = 'ماوەی بەکارهێنان دەبێت ژمارەیەک بێت لە ١ تا ٣٦٥٠ ڕۆژ');
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final r = await StoreService.saveItem(
        id: widget.item?.id,
        name: _name.text,
        unit: _unit.text,
        kind: _fuel ? 'fuel' : 'item',
        min: num.tryParse(_min.text.trim()) ?? 0,
        active: _active,
        lifeDays: _fuel ? null : life,
      );
      if (!mounted) return;
      if (r == 'ok') return Navigator.pop(context, true);
      setState(() => _err = r == 'duplicate' ? 'ئەم ناوە پێشتر هەیە' : StoreService.message(r));
    } catch (e) {
      if (mounted) setState(() => _err = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StoreSheet(
    title: widget.item == null ? 'کەرەستەی نوێ' : 'دەستکاری ${widget.item!.name}',
    subtitle: widget.item == null ? 'ناو و یەکە بنووسە؛ بڕەکەی دواتر بە «هاتن» زیاد دەکەیت' : 'ناو، یەکە و ئاگادارکردنەوەی کەمبوون',
    icon: widget.item == null ? Icons.add_box_rounded : Icons.edit_note_rounded,
    busy: _busy,
    footer: storeMainButton(
      key: const Key('item-save'),
      label: 'پاشەکەوتکردن',
      busy: _busy,
      onPressed: _save,
    ),
    children: [
      TextField(controller: _name, enabled: !_busy, decoration: storeInput('ناو (بۆ نموونە: دەستکێش)')),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: TextField(controller: _unit, enabled: !_busy, decoration: storeInput('یەکە (دانە، لیتر، جووت)')),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _min,
              enabled: !_busy,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: storeInput('ئاگادارم بکەرەوە کە کەمتر بوو لە'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _fuel,
        onChanged: _busy ? null : (v) => setState(() => _fuel = v),
        title: const Text('سووتەمەنییە (گاز)'),
        subtitle: const Text('بە ئۆتۆمبێل دەدرێت و لەگەڵ کیلۆمەتر تۆمار دەکرێت'),
      ),
      if (!_fuel) ...[
        TextField(
          key: const Key('item-life'),
          controller: _life,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          decoration: storeInput('ماوەی بەکارهێنانی ئاسایی (ڕۆژ)، بۆ نموونە جزمە 180'),
        ),
        Padding(
          padding: EdgeInsets.only(top: 4, bottom: 4),
          child: Text(
            'ئەگەر کەسێک پێش تەواوبوونی ئەم ماوەیە داوای تازە بکات، لە کاتی دان ئاگادار دەکرێیتەوە. بەتاڵی بهێڵە ئەگەر نایەوێت.',
            style: TextStyle(color: _muted, fontSize: AppText.sm, height: 1.5),
          ),
        ),
      ],
      if (widget.item != null && widget.admin)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _active,
          onChanged: _busy ? null : (v) => setState(() => _active = v),
          title: const Text('چالاک'),
        ),
      if (_err != null) storeError(_err!),
    ],
  );
}

// ── ئەدمین: بەرپرسانی مەخزەن (لە لیستی ئیدارە) ──
class _KeepersSheet extends StatefulWidget {
  const _KeepersSheet();

  @override
  State<_KeepersSheet> createState() => _KeepersSheetState();
}

class _KeepersSheetState extends State<_KeepersSheet> {
  List<StoreKeeper>? _list;
  String? _err;
  String _q = '';
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await StoreService.keepers();
      if (mounted) setState(() => _list = l);
    } catch (e) {
      if (mounted) setState(() => _err = friendlyError(e));
    }
  }

  Future<void> _toggle(StoreKeeper k, bool v) async {
    setState(() => _busy.add(k.profileId!));
    final r = await StoreService.setKeeper(k.profileId!, v);
    if (!mounted) return;
    setState(() => _busy.remove(k.profileId));
    if (r == 'ok') {
      attSnack(context, v ? '${k.name} بوو بە بەرپرسی مەخزەن' : '${k.name} لابرا');
      _load();
    } else {
      setState(() => _err = StoreService.message(r));
    }
  }

  /// ئەکاونتی نییە ← پرۆفایلەکەی (بەشی ئەکاونت) دەکرێتەوە بۆ دروستکردن
  Future<void> _openAccount(StoreKeeper k) async {
    if (k.workerId == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => WorkerProfileScreen(workerId: k.workerId!, initialTab: 3, mode: ProfileMode.admin),
    ));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = _list ?? const <StoreKeeper>[];
    final q = _q.trim();
    final shown = [for (final k in all) if (q.isEmpty || k.name.contains(q) || (k.title ?? '').contains(q)) k];
    final on = all.where((k) => k.on).length;
    return StoreSheet(
      title: 'بەرپرسانی مەخزەن',
      subtitle: 'کێ دەتوانێت کەرەستە و گاز وەربگرێت و بیدات',
      icon: Icons.admin_panel_settings_rounded,
      children: [
        Text(
          'لە ستافی ئیدارە هەڵیبژێرە. بەرپرس دەتوانێت کەرەستە و گاز داخل بکات و بیدات.'
          '${on > 0 ? '\nئێستا $on بەرپرس هەیە.' : ''}',
          style: TextStyle(color: _muted, height: 1.5),
        ),
        const SizedBox(height: 10),
        if (all.length > 6)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              key: const Key('keeper-search'),
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'گەڕان بە ناو یان پیشە', isDense: true),
            ),
          ),
        if (_err != null) storeError(_err!),
        if (_list == null && _err == null)
          const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
        for (final k in shown) _row(k),
        if (_list != null && all.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('هیچ ستافێکی ئیدارە نییە. لە «کارمەندان» پیشەی کەسەکە بکە بە «ستاف».',
                textAlign: TextAlign.center, style: TextStyle(color: _muted)),
          ),
      ],
    );
  }

  Widget _row(StoreKeeper k) {
    final busy = k.profileId != null && _busy.contains(k.profileId);
    return Container(
      key: Key('keeper-${k.workerId ?? k.profileId}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: k.on ? AppColors.mint : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: k.on ? AppColors.present.withValues(alpha: .45) : _line),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: 19,
          backgroundColor: k.on ? AppColors.present : AppColors.paper,
          child: Icon(k.on ? Icons.inventory_2_rounded : Icons.business_center_rounded,
              size: 19, color: k.on ? Colors.white : _muted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
            Text(
              [
                if ((k.title ?? '').isNotEmpty) k.title!,
                if (!k.staff) 'دەرەوەی ئیدارە',
                if (!k.hasAccount) 'ئەکاونتی نییە',
              ].join(' • '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: AppText.sm, color: k.hasAccount ? _muted : AppColors.hiVis),
            ),
          ]),
        ),
        if (!k.hasAccount)
          OutlinedButton.icon(
            key: Key('keeper-account-${k.workerId}'),
            onPressed: () => _openAccount(k),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: const Text('ئەکاونت'),
          )
        else if (busy)
          const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
        else
          Switch(key: Key('keeper-switch-${k.workerId ?? k.profileId}'), value: k.on, onChanged: (v) => _toggle(k, v)),
      ]),
    );
  }
}
