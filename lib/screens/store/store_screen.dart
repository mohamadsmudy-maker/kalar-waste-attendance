// lib/screens/store/store_screen.dart
//
// 📦 مەخزەن: کەرەستە (بڕی ماوە)، ئۆتۆمبێلەکان (کیلۆمەتر و گاز)، مێژوو.
// دوگمەی سەرەکی «دان»: QR ـی کرێکار یان ئۆتۆمبێل دەخوێنێتەوە؛ «گاز بدە» تەنها هی ئۆتۆمبێل.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/attendance_service.dart' show AttendanceService;
import '../../services/digits.dart';
import '../../services/store_service.dart';
import '../../services/import_lists.dart';
import '../admin/excel_import_screen.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../attendance_widgets.dart';
import '../receipts_screen.dart';
import '../worker_profile_screen.dart' show WorkerProfileScreen, ProfileMode;
import '../../services/store_report.dart' show ReportSpan, kuMonths;
import '../../services/store_ledger.dart';
import '../reports/fuel_report_screen.dart';
import 'fuel_quota_screen.dart';
import 'store_history.dart';
import 'store_issue_screen.dart';
import 'store_lots_screen.dart';
import 'store_report_screen.dart';
import 'store_widgets.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/app_window.dart';
import '../../widgets/min_box.dart';
import '../../widgets/pro_ui.dart';
import '../../widgets/refresh_bus.dart';

Color get _deep => AppColors.brandDeep;
Color get _bg => AppColors.paper;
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
  return '${t.day}/${t.month}/${t.year}';
}

/// پەڕەی «دان» بە QR. → true: دەبێت مەخزەن نوێ بکرێتەوە
Future<bool> openStoreIssue(BuildContext context, List<StoreItem> items, List<StoreVehicle> vehicles,
    {StoreTarget? to, StoreItem? item}) async {
  final changed = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => StoreIssueScreen(items: items, target: to, item: item, vehicles: vehicles)),
  );
  return changed != false; // null: گەڕانەوە یان چوون بۆ «بە کۆمەڵ»
}

/// هاتنی کەرەستە، یان گاز ئەگەر [fuel]. → true ئەگەر تۆمار کرا
Future<bool> openStoreReceive(BuildContext context, List<StoreItem> all, {required bool fuel, StoreItem? item}) async {
  final items = all.where((i) => i.active && i.fuel == fuel).toList();
  if (items.isEmpty) return false;
  final ok = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: BoxConstraints(maxWidth: items.length > 1 ? 1080 : 620),
    builder: (_) => StoreReceiveSheet(items: items, initial: items.where((i) => i.id == item?.id).firstOrNull),
  );
  if (ok == true && context.mounted) attSnack(context, fuel ? 'هاتنی گاز تۆمار کرا' : 'هاتنی کەرەستە تۆمار کرا');
  return ok == true;
}

/// چەندی ماوە (0..1): بەراورد بە کەمترین بڕ، ئەگەر نەبوو بە هەموو ئەوەی هاتووە
double storeLevel(StoreItem i) {
  final ref = !i.fuel && i.minQty > 0 ? i.minQty * 3 : i.inQty;
  return ref <= 0 ? 0 : (i.onHand / ref).clamp(0, 1).toDouble();
}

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

class _StoreScreenState extends State<StoreScreen> with RefreshOn {
  @override
  void onRefreshAll() => _load();

  List<StoreItem>? _items;
  List<StoreVehicle>? _vehicles;
  List<StoreMove>? _moves;
  bool _error = false;

  /// گازی نائاسایی ٣٠ ڕۆژی ڕابردوو (تەنها سەرپەرشتیار)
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
    if (await openStoreIssue(context, items, _vehicles ?? const [], to: to, item: item) && mounted) _load();
  }

  void _reports([ReportSpan span = ReportSpan.month]) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => StoreReportScreen(initial: span)));
  }

  Future<void> _receive([StoreItem? item]) async {
    if (await openStoreReceive(context, _items ?? const [], fuel: widget.fuelOnly, item: item) && mounted) _load();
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
                inputFormatters: wholeInput,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(suffixText: 'کم', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, parseWhole(c.text)),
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
    final c = TextEditingController(text: numText(it.onHand));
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
                key: const Key('count-qty'),
                controller: c,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: decimalInput,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(suffixText: it.unit, border: const OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            // خانەی بەتاڵ یان هەڵە: دوگمەکە ناچالاکە، نەک بە بێدەنگی هیچ نەکات
            ValueListenableBuilder(
              valueListenable: c,
              builder: (_, v, _) {
                final n = parseNum(v.text);
                return FilledButton(
                  onPressed: n == null ? null : () => Navigator.pop(ctx, n),
                  child: const Text('تۆمارکردنی ژماردن'),
                );
              },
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
              color: AppColors.fg(r.diff < 0 ? attRed : AppColors.present),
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
    final v = await showAppWindow<String>(
      context,
      maxWidth: 560,
      (ctx) {
        final empty = it.onHand <= 0;
        final c = empty || it.low ? AppColors.danger : AppColors.present;
        // کرداری سەرەکی: ئەگەر شتێک ماوە «دان»، دەنا «هاتن»
        Widget main(String key, IconData icon, String label, {required bool primary, bool enabled = true}) {
          final onTap = enabled ? () => Navigator.pop(ctx, key) : null;
          final text = Text(label, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900));
          final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg));
          return Expanded(
            child: MinBox(
              height: 54,
              child: primary
                  ? FilledButton.icon(
                      key: Key('item-act-$key'),
                      style: FilledButton.styleFrom(shape: shape),
                      onPressed: onTap,
                      icon: Icon(icon, size: 21),
                      label: text)
                  : OutlinedButton.icon(
                      key: Key('item-act-$key'),
                      style: OutlinedButton.styleFrom(shape: shape),
                      onPressed: onTap,
                      icon: Icon(icon, size: 21),
                      label: text),
            ),
          );
        }

        Widget more(String key, IconData icon, String title, String sub) => ProCard(
              inkKey: Key('item-act-$key'),
              radius: AppRadius.lg,
              padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
              onTap: () => Navigator.pop(ctx, key),
              child: Row(children: [
                ProIcon(icon, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800, height: 1.4)),
                    Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, height: 1.4, color: _muted)),
                  ]),
                ),
              ]),
            );
        final facts = [
          if (it.monthOut > 0) ('ئەم مانگە دراوە', '${storeQty(it.monthOut)} ${it.unit}'),
          if (it.avgMonth > 0) ('بەکارهێنانی مانگانە', '≈ ${storeQty(it.avgMonth)} ${it.unit}'),
          if (it.minQty > 0) ('کەمترین بڕ', '${storeQty(it.minQty)} ${it.unit}'),
          if (it.buySuggestion != null) ('پێشنیاری کڕین', '${storeQty(it.buySuggestion!)} ${it.unit}'),
          if (it.avgPrice != null) ('نرخی دانەیەک', '${storeQty(it.avgPrice!)} دینار'),
          if (it.lifeDays != null) ('ماوەی بەکارهێنان', '${it.lifeDays} ڕۆژ'),
        ];
        return AppWindow(
          key: const Key('item-menu'),
          title: it.name,
          subtitle: empty ? (_never(it) ? 'هێشتا نەهاتووە' : 'نەماوە') : (it.low ? 'کەم بووە' : 'لە مەخزەندایە'),
          icon: _itemIcon(it),
          accent: empty || it.low ? attRed : AppColors.brand,
          trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(storeQty(it.onHand),
                style: TextStyle(
                    color: AppColors.fg(c), fontFamily: AppTheme.display, fontWeight: FontWeight.w900, fontSize: AppText.h1, height: 1.1)),
            Text('${it.unit} ماوە', style: TextStyle(color: _muted, fontSize: AppText.sm)),
          ]),
          children: [
            const SizedBox(height: 6),
            Row(children: [
              if (!empty) ...[
                main('out', Icons.qr_code_scanner_rounded, 'دان', primary: true),
                const SizedBox(width: 10),
              ],
              main('in', Icons.move_to_inbox_rounded, 'هاتن', primary: empty),
            ]),
            if (facts.isNotEmpty) ...[
              const SizedBox(height: 14),
              ProGrid(minWidth: 150, maxCols: 3, minCols: 2, gap: 8, children: [
                for (final (label, value) in facts)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: _muted)),
                      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                    ]),
                  ),
              ]),
            ],
            const SizedBox(height: 14),
            ProGrid(minWidth: 200, maxCols: 2, children: [
              more('hist', Icons.history_rounded, 'مێژوو', 'هەموو جوڵەکانی'),
              more('count', Icons.fact_check_rounded, it.fuel ? 'پێوانەی تانک' : 'ژماردن', 'ژمارەی ڕاستەقینە بنووسە'),
              more('counts', Icons.rule_rounded, 'مێژووی ژماردن', 'جیاوازییە تۆمارکراوەکان'),
              more('edit', Icons.edit_rounded, 'دەستکاری', 'ناو، یەکە و کەمترین بڕ'),
            ]),
          ],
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

  /// کۆمپیوتەر: هەمان شێوەی تابەکانی بەشەکانی تر
  PreferredSizeWidget _deskTabs() => PreferredSize(
        preferredSize: const Size.fromHeight(ProDesk.tabs),
        child: Builder(builder: (context) {
          final tabs = DefaultTabController.of(context);
          return AnimatedBuilder(
            animation: tabs,
            builder: (_, _) => ProTabStrip(
              items: [
                widget.fuelOnly
                    ? (Icons.local_gas_station_rounded, 'گازی ئۆتۆمبێل', 0)
                    : (Icons.inventory_2_rounded, 'کەرەستە', 0),
                (Icons.history_rounded, 'مێژوو', 0),
              ],
              at: tabs.index,
              onTap: tabs.animateTo,
            ),
          );
        }),
      );

  @override
  Widget build(BuildContext context) {
    final desk = ProDesk.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 2,
        initialIndex: widget.initialTab.clamp(0, 1),
        child: Scaffold(
          backgroundColor: _bg,
          appBar: ProBar(
            line: false,
            title: ProBarTitle(widget.fuelOnly ? 'گاز' : 'مەخزەن',
                subtitle: widget.fuelOnly ? 'گازی ئۆتۆمبێلەکان' : 'کەرەستە و ئامرازەکان'),
            actions: [
              if (MediaQuery.sizeOf(context).width >= _wideAt)
                IconButton(
                  key: const Key('store-refresh'),
                  tooltip: 'نوێکردنەوە',
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                ),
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
                padding: EdgeInsetsDirectional.only(end: desk ? 0 : 10),
                child: PopupMenuButton<String>(
                  key: const Key('store-more'),
                  tooltip: 'ئامرازەکانی تر',
                  icon: desk ? const Icon(Icons.apps_rounded) : null,
                  position: PopupMenuPosition.under,
                  onSelected: _runTool,
                  itemBuilder: (_) => [
                    for (final t in _tools())
                      PopupMenuItem(
                        value: t.$1,
                        child: Row(children: [
                          Icon(t.$2, color: AppColors.fg(_deep), size: 22),
                          const SizedBox(width: 12),
                          Flexible(child: Text(t.$3, style: const TextStyle(fontWeight: FontWeight.w700))),
                        ]),
                      ),
                  ],
                  child: desk ? null : Container(
                    // لانیکەم ٤٨×٤٨ بۆ ئەوەی بە پەنجە بە ئاسانی دابگیرێت
                    constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: Colors.white24),
                    ),
                    // شاشەی پان: ئامرازەکان لە پانێڵی لای ڕاستیش دیارن، بۆیە لێرە تەنها ئایکۆنە
                    child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.apps_rounded, color: Colors.white, size: 20),
                      // مۆبایلی سەرپەرشتیار سێ دوگمەی تریشی هەیە: بێ نووسین، تا ناوی پەڕەکە نەبڕێت
                      if (MediaQuery.sizeOf(context).width < _wideAt &&
                          (!widget.admin || MediaQuery.sizeOf(context).width >= 480)) ...[
                        const SizedBox(width: 6),
                        const Text('ئامرازەکان', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                      ],
                    ]),
                  ),
                ),
              ),
            ],
            bottom: desk ? _deskTabs() : TabBar(
              // شاشەی پان: تابەکان لە ناوەڕاستن، نەک هەریەکە لە لایەکی شاشە
              isScrollable: MediaQuery.sizeOf(context).width >= _wideAt,
              tabAlignment: MediaQuery.sizeOf(context).width >= _wideAt ? TabAlignment.center : null,
              indicatorColor: _gold,
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: const Color(0xBFFFFFFF),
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
                          child: MinBox(
                            height: 54,
                            child: FilledButton.icon(
                              key: const Key('store-give'),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.fill(AppColors.brand),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                              ),
                              onPressed: () => _issue(
                                  item: widget.fuelOnly ? _items!.where((i) => i.fuel && i.active).firstOrNull : null),
                              icon: Icon(Icons.qr_code_scanner_rounded, color: AppColors.goldOnBrand),
                              label: Text(widget.fuelOnly ? 'گاز بدە' : 'دان',
                                  style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: MinBox(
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
                        // گاز بە کۆمەڵ نادرێت: تەنها لە مەخزەن
                        if (!widget.fuelOnly) ...[
                          const SizedBox(width: 10),
                          Expanded(
                          flex: 2,
                          child: MinBox(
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
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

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
          SizedBox(height: wide ? 16 : 12),
          _reportBanner(),
          SizedBox(height: wide ? 24 : 16),
          if (empty) ...[_emptyStore(), const SizedBox(height: 16)],
          _sectionTitle('کەرەستەکان', '${rest.where((i) => i.active).length} جۆر'),
          const SizedBox(height: 12),
          ProGrid(minWidth: 215, maxCols: 5, minCols: 2, gap: 12, children: [
            for (final it in rest)
              _ItemTile(
                item: it,
                state: !it.active
                    ? _Stock.off
                    : _never(it)
                    ? _Stock.never
                    : it.onHand <= 0
                    ? _Stock.out
                    : it.low
                    ? _Stock.low
                    : _Stock.ok,
                onTap: () => _itemMenu(it),
              ),
          ]),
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
              constraints: const BoxConstraints(maxWidth: ProWidth.page + 2 * ProDesk.side),
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ListView(
                              padding: const EdgeInsetsDirectional.fromSTEB(ProDesk.side, 20, 16, 28), children: main),
                        ),
                        SizedBox(
                          width: 364,
                          child: ListView(
                            padding: const EdgeInsetsDirectional.fromSTEB(0, 20, 24, 28),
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
    final outs = (_moves ?? const <StoreMove>[])
        .where((m) => (m.kind == 'out' || m.kind == 'lot') && !_isFuelMove(m) && m.at.year == now.year && m.at.month == now.month)
        .length;
    num value = 0;
    for (final i in items) {
      if (i.avgPrice != null && i.onHand > 0) value += i.onHand * i.avgPrice!;
    }
    return ProGrid(minWidth: wide ? 195 : 215, maxCols: 4, minCols: 2, gap: wide ? 16 : 10, even: true, children: [
      ProStat(icon: Icons.inventory_2_rounded, label: 'جۆری کەرەستە', value: '$active'),
      ProStat(
        icon: Icons.report_gmailerrorred_rounded,
        label: 'پێویستی بە هاتنە',
        value: '$needs',
        color: needs > 0 ? attRed : AppColors.present,
      ),
      ProStat(
        icon: Icons.outbox_rounded,
        label: 'دانی ئەم مانگە',
        value: '$outs',
        unit: 'جار',
        color: _fuelC,
        onTap: _reports,
      ),
      ProStat(
        icon: Icons.payments_rounded,
        label: 'بەهای ماوە',
        value: value > 0 ? storeQty(value.round()) : '—',
        unit: value > 0 ? 'دینار' : null,
        color: attBlue,
        note: value > 0 ? null : 'نرخ لە کاتی هاتن بنووسە',
      ),
    ]);
  }

  /// گازی نائاسایی (سەرپەرشتیار)
  Widget _fuelAlertCard() {
    final a = _fuelAlerts;
    return ProCard(
      inkKey: const Key('fuel-alerts'),
      onTap: _openFuelAlerts,
      accent: attRed,
      border: attRed.withValues(alpha: .4),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ProHeading('گازی نائاسایی',
            icon: Icons.warning_amber_rounded,
            color: attRed,
            count: a.length,
            hint: 'لە 30 ڕۆژی ڕابردوودا',
            trailing: Icon(Icons.chevron_right_rounded, color: _muted)),
        const SizedBox(height: 8),
        for (final x in a.take(3))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              ProVehicleBadge(x.vehicle, width: 48, height: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${x.at.day}/${x.at.month} • ${ProVehicleBadge.isNumber(x.vehicle) ? '' : '${x.vehicle} • '}${storeQty(x.liters)} لیتر • ${x.title}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ]),
          ),
        if (a.length > 3)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('+ ${a.length - 3} ی تر، هەمووی ببینە',
                style: TextStyle(color: AppColors.fg(attRed), fontSize: AppText.sm, fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }

  /// چوونە ناو ڕاپۆرت: هەفتە / مانگ / ساڵ
  Widget _reportBanner() {
    Widget btn(ReportSpan s, String t) => OutlinedButton(
          key: Key('banner-${s.name}'),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: _line),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
          ),
          onPressed: () => _reports(s),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(t, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w800))),
        );
    const spans = [(ReportSpan.week, 'ئەم هەفتەیە'), (ReportSpan.month, 'ئەم مانگە'), (ReportSpan.year, 'ئەمساڵ')];
    const head = ProHeading('ڕاپۆرت و چارت', icon: Icons.insights_rounded, hint: 'کێ چی بردووە، گازی ئۆتۆمبێل و شۆفێر، وەرشە');
    return LayoutBuilder(
      builder: (context, c) => ProCard(
        inkKey: const Key('store-report-banner'),
        onTap: _reports,
        padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
        child: c.maxWidth >= 720
            ? Row(children: [
                const Expanded(child: head),
                for (final (s, t) in spans) ...[const SizedBox(width: 8), btn(s, t)],
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                head,
                const SizedBox(height: 10),
                Row(children: [
                  for (final (i, (s, t)) in spans.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: btn(s, t))],
                ]),
              ]),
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
                  backgroundColor: AppColors.fill(AppColors.brand),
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

  Widget _panel({required String title, IconData? icon, required List<Widget> children, Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: ProCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ProHeading(title, icon: icon, boxed: false, trailing: trailing),
            const SizedBox(height: 8),
            ...children,
          ]),
        ),
      );

  /// ئامرازەکانی تر: هەم لە دوگمەی «ئامرازەکان» ی سەرەوە، هەم لە پانێڵی شاشەی پان
  List<(String, IconData, String)> _tools() => [
    ('item', Icons.add_box_rounded, 'کەرەستەی نوێ'),
    ('counts', Icons.fact_check_rounded, 'مێژووی ژماردنەکان'),
    if (widget.admin) ('fuel', Icons.local_gas_station_rounded, 'گازی نائاسایی'),
    if (widget.admin) ('excel', Icons.upload_file_rounded, 'کەرەستەکان بە Excel'),
    ('reload', Icons.refresh_rounded, 'نوێکردنەوە'),
  ];

  void _runTool(String v) => switch (v) {
    'item' => _itemEdit(),
    'counts' => _openCounts(),
    'fuel' => _openFuelAlerts(),
    'excel' => _openExcel(),
    _ => _load(),
  };

  Future<void> _openExcel() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => const ExcelImportScreen(
            title: 'کەرەستەکانی مەخزەن بە Excel', load: ImportLists.storeItems, file: 'نوێکردنەوەی_مەخزەن')));
    if (ok == true) await _load();
  }

  /// ئامرازەکان وەک دوگمەی دیار لە شاشەی پان (نەک لە لیستێکی شاراوەدا)
  Widget _toolsPanel() => ProPanel(title: 'ئامرازەکان', icon: Icons.apps_rounded, children: [
        for (final t in _tools().where((t) => t.$1 != 'item' && t.$1 != 'reload'))
          ProLinkTile(key: Key('store-tool-${t.$1}'), icon: t.$2, title: t.$3, onTap: () => _runTool(t.$1)),
      ]);

  /// کارە خێراکان (تەنها لە شاشەی پان)
  Widget _actionsPanel() => ProHero(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'کارە خێراکان',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg),
        ),
        const SizedBox(height: 4),
        Text(
          widget.fuelOnly
              ? 'گاز تەنها بە سکانی QR ـی ئۆتۆمبێل دەدرێت، کە لای شۆفێرەکەیەتی'
              : 'دان بە سکانی QR ـی کرێکار یان ئۆتۆمبێل',
          style: const TextStyle(color: Colors.white70, fontSize: AppText.sm, height: 1.5),
        ),
        const SizedBox(height: 14),
        MinBox(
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

  Widget _ghost(IconData icon, String label, VoidCallback onTap, {Key? key}) => MinBox(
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
        icon: Icons.shopping_cart_rounded,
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
      icon: Icons.shopping_cart_rounded,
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
                  Icon(_itemIcon(i), size: 20, color: AppColors.fg(i.onHand <= 0 ? attRed : _fuelC)),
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
                    style: TextStyle(color: AppColors.fg(i.onHand <= 0 ? attRed : _fuelC), fontWeight: FontWeight.w800),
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
        icon: Icons.history_rounded,
        trailing: list.isEmpty
            ? null
            : TextButton(onPressed: () => DefaultTabController.of(ctx).animateTo(1), child: const Text('هەمووی')),
        children: list.isEmpty
            ? [Text('هێشتا هیچ جوڵەیەک نییە', style: TextStyle(color: _muted))]
            : [
                for (final (i, m) in list.indexed) ...[
                  if (i > 0) Divider(height: 1, color: _line),
                  MoveTile(m: m, compact: true),
                ],
              ],
      ),
    );
  }

  // ── گاز ──
  String _vq = '';
  String _vf = 'all';

  static bool _over(StoreVehicle v) => (v.fuelLeft ?? 0) < 0;

  Widget _vehicleTab() {
    final list = _vehicles!;
    if (list.isEmpty) {
      return ProPage(children: [
        attEmptyView(Icons.local_shipping_outlined, 'هیچ ئۆتۆمبێلێک نییە',
            hint: 'سەرپەرشتیار لە بەشی «ئۆتۆمبێلەکان» زیادیان دەکات.', card: true),
      ]);
    }
    bool inFilter(StoreVehicle v, String f) => switch (f) {
          'given' => v.fuelMonth > 0,
          'over' => _over(v),
          'nokm' => v.odometer == null,
          _ => true,
        };
    int count(String f) => list.where((v) => inFilter(v, f)).length;
    final q = _vq.toLowerCase();
    final shown = [
      for (final v in list)
        if (inFilter(v, _vf) && (q.isEmpty || '${v.name} ${v.plate ?? ''} ${v.driver ?? ''}'.toLowerCase().contains(q))) v,
    ];
    // ئەوانەی گاز یان کیلۆمەتریان هەیە یەکەم؛ ئەوانەی هێشتا هیچیان نییە ڕیزێکی کورتیان هەیە لە ژێریاندا
    final active = [for (final v in shown) if (!_blankGas(v)) v];
    final blank = [for (final v in shown) if (_blankGas(v)) v];
    Widget filter(String key, IconData icon, String label, Color color) => ProStat(
          inkKey: Key('gas-filter-$key'),
          icon: icon,
          label: label,
          value: '${count(key)}',
          color: color,
          quiet: count(key) == 0,
          selected: _vf == key,
          onTap: () => setState(() => _vf = _vf == key ? 'all' : key),
        );
    final search = ProSearch(
      fieldKey: const Key('gas-search'),
      hint: 'گەڕان: ژمارە، تابلۆ، شۆفێر…',
      onChanged: (v) => setState(() => _vq = v.trim()),
    );
    final title = ProHeading('ئۆتۆمبێلەکان', count: shown.length);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final space = wide ? 16.0 : 12.0;
    final gap = SizedBox(height: space);
    // یەک ئۆتۆمبێل: کارتێکی پان، نەک کارتێکی تەنیا لە سێیەکی پەڕەکەدا
    final alone = wide && active.length == 1;
    return RefreshIndicator(
      onRefresh: _load,
      child: ProPage(children: [
        if (_fuelAlerts.isNotEmpty) ...[_fuelAlertCard(), gap],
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
          gap,
        ],
        ProGrid(minWidth: 340, maxCols: 2, gap: space, children: [_quotaCard(list), _fuelReportCard()]),
        gap,
        ProGrid(minWidth: 220, maxCols: 4, minCols: 2, gap: space, even: true, children: [
          filter('all', Icons.local_shipping_rounded, 'هەموو ئۆتۆمبێلەکان', AppColors.brand),
          filter('given', Icons.local_gas_station_rounded, 'گازی وەرگرتووە', _fuelC),
          filter('over', Icons.trending_up_rounded, 'زیاتر لە پێویست', attRed),
          filter('nokm', Icons.speed_rounded, 'بێ کیلۆمەتر', AppColors.hiVisText),
        ]),
        SizedBox(height: wide ? 24 : 16),
        LayoutBuilder(
          builder: (_, c) => c.maxWidth >= 760
              ? Row(children: [Expanded(child: title), SizedBox(width: ProSearch.width, child: search)])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [title, const SizedBox(height: 8), search]),
        ),
        const SizedBox(height: 12),
        if (shown.isEmpty)
          attEmptyView(Icons.search_off_rounded, 'بەم فلتەرە هیچ ئۆتۆمبێلێک نییە', card: true)
        else ...[
          if (active.isNotEmpty)
            ProGrid(
                minWidth: 330,
                maxCols: active.length.clamp(1, 3),
                gap: space,
                even: true,
                children: [for (final v in active) _vehicleCard(v, wide: alone)]),
          if (blank.isNotEmpty) ...[
            if (active.isNotEmpty) ...[
              const SizedBox(height: 24),
              ProHeading('هێشتا گاز و کیلۆمەتریان نییە', count: blank.length, color: _muted),
              const SizedBox(height: 10),
            ],
            ProGrid(minWidth: 330, maxCols: 3, gap: wide ? 12 : 10, children: [for (final v in blank) _vehicleCard(v)]),
          ],
        ],
        const SizedBox(height: 16),
        const ProHint(
          'لێرە تەنها گازدان و کیلۆمەترە. بەڵگەنامە، شۆفێر و ستیکەری QR لە بەشی «ئۆتۆمبێلەکان» ن.',
          key: Key('store-fuel-hint'),
        ),
      ]),
    );
  }

  /// گازی پێویستی مانگانە: چەندی دیاری کراوە و چەندی دراوە
  Widget _quotaCard(List<StoreVehicle> list) {
    final set = list.where((v) => v.fuelQuota != null).toList();
    final need = set.fold<num>(0, (a, v) => a + v.fuelQuota!);
    final given = set.fold<num>(0, (a, v) => a + v.fuelMonth);
    return ProCard(
      inkKey: const Key('fuel-quota'),
      onTap: () async {
        final ok = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (_) => FuelQuotaScreen(vehicles: list)),
        );
        if (ok == true) _load();
      },
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ProHeading('گازی پێویستی مانگانە',
            icon: Icons.tune_rounded,
            color: _fuelC,
            hint: set.isEmpty
                ? 'بۆ هەر ئۆتۆمبێلێک دیاری بکە'
                : '${storeQty(given)} لە ${storeQty(need)} لیتر دراوە • ${set.length} ئۆتۆمبێل',
            trailing: Icon(Icons.chevron_right_rounded, color: _muted)),
        if (set.isNotEmpty) ...[
          const SizedBox(height: 10),
          ProMeter(need <= 0 ? 0 : given / need, color: given > need ? attRed : _fuelC),
        ],
      ]),
    );
  }

  Widget _fuelReportCard() => ProCard(
        inkKey: const Key('fuel-report'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FuelReportScreen())),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ProHeading('ڕاپۆرتی گاز',
              icon: Icons.insights_rounded,
              hint: 'هەر ئۆتۆمبێل و شۆفێرێک، بەراورد و PDF',
              trailing: Icon(Icons.chevron_right_rounded, color: _muted)),
        ]),
      );

  Widget _vehicleCard(StoreVehicle v, {bool wide = false}) => _VehicleCard(
        v: v,
        wide: wide,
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
  Widget _historyTab() => RefreshIndicator(
        onRefresh: _load,
        child: StoreMoveList(
          moves: [for (final m in _moves!) if (_isFuelMove(m) == _histFuel) m],
          onReturn: _giveBack,
          emptyText: _histFuel ? 'هێشتا گاز نەدراوە' : 'هێشتا هیچ جوڵەیەک نییە. بە «هاتن» کەرەستە داخلی مەخزەن بکە.',
          actions: [
            OutlinedButton.icon(
              key: const Key('history-report'),
              style: OutlinedButton.styleFrom(backgroundColor: AppColors.surface),
              onPressed: _histFuel
                  ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FuelReportScreen()))
                  : _reports,
              icon: const Icon(Icons.insights_rounded, size: 20),
              label: const Text('ڕاپۆرت', maxLines: 1),
            ),
            OutlinedButton.icon(
              key: const Key('ledger-pdf'),
              style: OutlinedButton.styleFrom(backgroundColor: AppColors.surface),
              onPressed: _ledgerBusy ? null : _ledgerPdf,
              icon: _ledgerBusy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.picture_as_pdf_rounded, size: 20),
              label: const FittedBox(child: Text('PDFی هاتن و دان', maxLines: 1)),
            ),
          ],
        ),
      );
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
  if (has(['بێڵ', 'خاکەناس', 'پاچ'])) return Icons.construction_rounded;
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
    final cap = storeLevel(item);
    final pct = (cap * 100).round();
    final barColor = item.low ? attRed : _gold;

    final tank = SizedBox(
      width: 58,
      height: 112,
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
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                // ئاستی گاز لە ناوەڕاست بەرزتر بوو: ژمارەکە لەسەر زەردەکەیە، بۆیە تۆخە
                style: TextStyle(
                    color: !never && cap >= .5 ? AppColors.brandDeep : Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.xl),
              ),
            ),
          ),
        ],
      ),
    );

    Widget stat(String label, String value) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  maxLines: 1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.lg)),
            ),
          ]),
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
                          ? _Badge('نەماوە', attRed)
                          : _Badge('کەمە', attRed),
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
                  fontSize: 40,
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

    return ProHero(
          onTap: onTap,
          mark: wide,
          padding: EdgeInsets.all(wide ? 20 : 18),
          child: wide
              ? Row(
                  children: [
                    tank,
                    const SizedBox(width: 22),
                    Expanded(flex: 5, child: head),
                    Container(
                      width: 1,
                      height: 96,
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
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(color: color.a == 1 ? AppColors.fill(color) : color, borderRadius: BorderRadius.circular(AppRadius.xl)),
    child: Text(
      text,
      style: const TextStyle(color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w800),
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
    final level = storeLevel(item);
    final quiet = state == _Stock.never || state == _Stock.off;
    return ProCard(
      onTap: onTap,
      border: state == _Stock.out || state == _Stock.low ? tone.withValues(alpha: .45) : null,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Opacity(
        opacity: state == _Stock.off ? .5 : 1,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              ProIcon(_itemIcon(item), color: quiet ? _muted : AppColors.brand, size: 36),
              const SizedBox(width: 10),
              Expanded(
                // دوو دێڕ (بە هەمان بەرزیی ئایکۆنەکە)، بۆ ئەوەی ناوی درێژ نەبڕدرێت
                child: Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, height: 1.25),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: storeQty(item.onHand),
                        style: TextStyle(
                          fontFamily: AppTheme.display,
                          fontSize: AppText.h1,
                          fontWeight: FontWeight.w800,
                          color: state == _Stock.out
                              ? AppColors.fg(attRed)
                              : quiet
                              ? _muted
                              : AppColors.ink,
                        ),
                      ),
                      TextSpan(text: '  ${item.unit}', style: TextStyle(color: _muted, fontSize: AppText.sm)),
                    ]),
                    maxLines: 1,
                  ),
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 6),
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: ProTag(badge, color: tone, solid: !quiet))),
              ],
            ]),
            const SizedBox(height: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ProMeter(quiet ? 0 : level, color: tone, height: 5),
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
            ]),
          ],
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
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: AppColors.fg(c)),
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

/// هێشتا هیچی نییە: ڕیزی سفرەکان نانووسرێت، تەنها ئەوەی پێویستە بکرێت
bool _blankGas(StoreVehicle v) => v.odometer == null && v.kmMonth <= 0 && v.fuelMonth <= 0 && v.fuelQuota == null;

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.v, required this.onKm, required this.onHistory, this.wide = false});
  final StoreVehicle v;
  final VoidCallback onKm, onHistory;

  /// تەنها یەک کارت لە ڕیزەکەدا: کیلۆمەتر و ژمارەکان لە تەنیشت ناوەکەدان
  final bool wide;

  /// هێشتا هیچی نییە: یەک ڕیز، دەستلێدان ← نووسینی کیلۆمەتر
  Widget _short(BuildContext context) {
    final name = v.driver ?? 'شۆفێری بۆ دانەنراوە';
    return ProCard(
      key: ValueKey('gas-${v.id}'),
      radius: AppRadius.lg,
      padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
      onTap: onKm,
      child: Row(children: [
        ProVehicleBadge(v.name),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ProVehicleBadge.isNumber(v.name) ? name : v.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontWeight: FontWeight.w900, height: 1.4, color: v.driver == null ? AppColors.fg(AppColors.hiVisText) : null)),
            if (!ProVehicleBadge.isNumber(v.name))
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: _muted)),
          ]),
        ),
        const SizedBox(width: 8),
        Icon(Icons.speed_rounded, size: 18, color: AppColors.fg(AppColors.brand)),
        const SizedBox(width: 6),
        Text('کیلۆمەتر بنووسە', style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.fg(AppColors.brand))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p100 = v.per100;
    if (_blankGas(v)) return _short(context);
    final number = ProVehicleBadge.isNumber(v.name);
    final over = (v.fuelLeft ?? 0) < 0;
    final noKm = v.odometer == null;
    final kmColor = noKm ? _muted : AppColors.fg(AppColors.brand);
    final history = IconButton(
        tooltip: 'مێژووی گاز',
        onPressed: onHistory,
        icon: const Icon(Icons.history_rounded),
        color: _muted,
        visualDensity: VisualDensity.compact);
    Widget stat(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.xs, color: _muted)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, height: 1.5)),
            ),
          ]),
        );
    final head = Row(children: [
          ProVehicleBadge(v.name, color: over ? attRed : null),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(number ? v.driver ?? 'شۆفێری بۆ دانەنراوە' : v.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          height: 1.4,
                          color: number && v.driver == null ? AppColors.fg(AppColors.hiVisText) : null)),
                ),
                if (v.plate?.isNotEmpty ?? false) ...[const SizedBox(width: 8), ProPlate(v.plate!)],
              ]),
              Text(
                [
                  if (!number) v.driver ?? 'شۆفێری بۆ دانەنراوە',
                  v.lastFuelAt == null
                      ? 'هێشتا گازی پێ نەدراوە'
                      : 'دوایین گاز: ${storeQty(v.lastFuel ?? 0)} لیتر، ${_ago(v.lastFuelAt)}',
                ].join(' • '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: AppText.sm, color: _muted),
              ),
            ]),
          ),
          if (!wide) history,
        ]);
    // کیلۆمەتر: دەستی لێ بدە بۆ نووسین
    final km = Material(
          color: AppColors.wash,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: onKm,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(children: [
                Icon(Icons.speed_rounded, size: 20, color: kmColor),
                const SizedBox(width: 10),
                Expanded(
                  child: noKm
                      ? Text('کیلۆمەتر دانەنراوە',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: kmColor))
                      : Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: storeQty(v.odometer!),
                              style: TextStyle(
                                  fontFamily: AppTheme.display,
                                  fontSize: AppText.lg,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: .6,
                                  fontFeatures: const [FontFeature.tabularFigures()]),
                            ),
                            TextSpan(text: '  کم', style: TextStyle(fontSize: AppText.sm, color: _muted)),
                          ]),
                        ),
                ),
                if (noKm)
                  Text('بینووسە',
                      style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w900, color: AppColors.fg(AppColors.brand)))
                else
                  Icon(Icons.edit_rounded, color: _muted, size: 17),
              ]),
            ),
          ),
        );
    final stats = Row(children: [
      stat('کیلۆمەتری مانگ', '${storeQty(v.kmMonth.round())} کم'),
      stat('گازی مانگ', '${storeQty(v.fuelMonth)} لیتر'),
      stat('بۆ هەر 100 کم', p100 == null ? '—' : '${p100.toStringAsFixed(1)} لیتر'),
    ]);
    return ProCard(
      key: ValueKey('gas-${v.id}'),
      border: over ? attRed.withValues(alpha: .4) : null,
      padding: EdgeInsets.all(wide ? 16 : 14),
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (wide)
          Row(children: [
            Expanded(flex: 4, child: head),
            const SizedBox(width: 20),
            Expanded(flex: 3, child: km),
            const SizedBox(width: 24),
            Expanded(flex: 4, child: stats),
            const SizedBox(width: 8),
            history,
          ])
        else ...[
          head,
          const SizedBox(height: 12),
          km,
          const SizedBox(height: 12),
          stats,
        ],
        if (v.fuelQuota case final q?) ...[const SizedBox(height: 10), _QuotaBar(given: v.fuelMonth, quota: q)],
      ]),
    );
  }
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
  Widget build(BuildContext context) => AppPageScope.of(context)
      ? AppPageFrame(title: title, subtitle: subtitle, icon: icon, body: body, footer: footer, busy: busy, children: children)
      : PopScope(
    canPop: !busy,
    child: Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: AppSheetScope.isDialog(context) ? 1 : null,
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
    MinBox(
      height: 54,
      child: FilledButton.icon(
        key: key,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.fill(AppColors.brand),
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

  /// چەند بۆ خوارەوە ڕاکێشراوە (مۆبایل)
  double _dragged = 0;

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
    final q = parseNum(_qty.text);
    return q == null || q <= 0 ? null : q;
  }

  num? get _c => parseDinar(_cost.text);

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

  /// دەستکاریی هێڵێکی ناو وەسڵ: دەگەڕێتەوە بۆ فۆرمەکە (ئەوەی ئێستا نووسراوە لە شوێنی خۆی دەپارێزرێت)
  void _editLine(int i) {
    final (it, q, cost) = _lines[i];
    setState(() {
      _lines.removeAt(i);
      if (_q != null) _lines.add((_item, _q!, _c));
      _item = it;
      _qty.text = storeQty(q).replaceAll(',', '');
      _cost.text = cost == null ? '' : cost.toString();
      _err = null;
    });
    _qtyFocus.requestFocus();
  }

  /// داخستن بە هەڵە نابێت کەرەستەکانی ناو وەسڵ لەناو ببات
  Future<void> _confirmClose() async {
    final yes = await attConfirm(
      context,
      title: 'وەسڵەکە تۆمار نەکراوە',
      message: '${_lines.length} کەرەستە لەناو وەسڵەکەدایە. ئەگەر دایبخەیت لەناو دەچن.',
      action: 'داخستن',
    );
    if (yes && mounted) Navigator.pop(context);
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
    final qtyInput = StoreQtyInput(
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
          );
    final preview =
        StoreStockPreview(key: const Key('receive-preview'), item: _item, delta: _inLines(_item) + (_q ?? 0));
    final priceInput = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            key: const Key('receive-cost'),
            controller: _cost,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: wholeInput,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900),
            onChanged: (_) => setState(() {}),
            decoration: storeInput('نرخی گشتیی ئەم بڕە').copyWith(
              prefixIcon: const Icon(Icons.payments_rounded),
              suffixIcon: _unitTag('دینار'),
              suffixIconConstraints: const BoxConstraints(),
              contentPadding: wide ? const EdgeInsets.symmetric(horizontal: 14, vertical: 21) : null,
              helperText: wide && _cost.text.isEmpty && _item.avgPrice == null ? 'ئارەزوومەندانە' : null,
            ),
          ),
          _priceHint(),
        ]);
    // کۆمپیوتەر: بڕ و نرخی هەمان کەرەستە لەتەنیشت یەک؛ مۆبایل: دوو هەنگاوی جیا
    final qty = _step(
      ++step,
      'بڕی ${_item.name}',
      trailing: wide ? 'نرخ ئارەزوومەندانەیە' : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 6, child: qtyInput),
            const SizedBox(width: AppSpace.lg),
            Expanded(flex: 5, child: priceInput),
          ])
        else
          qtyInput,
        const SizedBox(height: AppSpace.md),
        preview,
      ]),
    );
    final price = wide ? const SizedBox.shrink() : _step(++step, 'نرخ', trailing: 'ئارەزوومەندانە', child: priceInput);
    final error = _err == null ? const SizedBox.shrink() : storeError(_err!);
    final receiptFields = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
    ]);
    const pad = EdgeInsets.fromLTRB(16, 4, 16, 16);
    final guardDrag = _lines.isNotEmpty && !AppSheetScope.isDialog(context) && !AppPageScope.of(context);
    return PopScope(
      canPop: _lines.isEmpty,
      onPopInvokedWithResult: (did, _) {
        if (!did && !_busy) _confirmClose();
      },
      // مۆبایل: ڕاکێشان بۆ خوارەوە PopScope نابینێت و بێ پرسیار دایدەخات؛
      // بۆیە کاتێک وەسڵەکە کەرەستەی تێدایە ئێرە ڕاکێشانەکە دەگرێت و پرسیار دەکات
      child: GestureDetector(
        excludeFromSemantics: true,
        onVerticalDragStart: guardDrag ? (_) => _dragged = 0 : null,
        onVerticalDragUpdate: guardDrag ? (d) => _dragged += d.delta.dy : null,
        onVerticalDragEnd: guardDrag
            ? (d) {
                if (_dragged > 120 || (d.primaryVelocity ?? 0) > 700) Navigator.maybePop(context);
              }
            : null,
        child: StoreSheet(
      title: _single ? 'هاتنی ${_item.name}' : 'هاتنی کەرەستە بۆ مەخزەن',
      subtitle: _single ? 'بڕ بنووسە و تۆماری بکە' : 'چەند کەرەستە دەتوانیت لە یەک وەسڵدا تۆمار بکەیت',
      icon: _single ? _itemIcon(_item) : Icons.move_to_inbox_rounded,
      busy: _busy,
      maxWidth: wide ? 1080 : 620,
      body: ColoredBox(
        color: AppColors.paper,
        child: wide
            // لای ڕاست کارەکە (کەرەستە، بڕ، نرخ)، لای چەپ وەسڵەکە کە لەگەڵ نووسین پڕ دەبێتەوە
            ? SingleChildScrollView(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    flex: 13,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 6, 16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [picker, qty, error]),
                    ),
                  ),
                  Expanded(
                    flex: 9,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(6, 16, 16, 16),
                      child: _receiptPanel(count, receiptFields),
                    ),
                  ),
                ]),
              )
            : SingleChildScrollView(
                padding: pad,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  picker,
                  qty,
                  price,
                  error,
                  if (_lines.isNotEmpty) ...[const SizedBox(height: AppSpace.md), _linesBox()],
                  _step(++step, 'وەسڵ و تێبینی', trailing: 'ئارەزوومەندانە', child: receiptFields),
                ]),
              ),
      ),
      footer: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (count > 0 && !wide) _summary(count),
        Row(children: [
          if (wide) Expanded(flex: 4, child: count > 0 ? _summary(count, inline: true) : _todo()),
          if (!_single) ...[
            Expanded(
              flex: 2,
              child: MinBox(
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
    )));
  }

  /// کورتەی وەسڵ لەسەر دوگمەکان: چی تۆمار دەکرێت و کۆی نرخ
  Widget _summary(int count, {bool inline = false}) => Padding(
        key: const Key('receive-summary'),
        padding: inline ? const EdgeInsetsDirectional.only(end: AppSpace.lg) : const EdgeInsets.only(bottom: 10),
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
          if (_total > 0 && !inline) // لە کۆمپیوتەر کۆی نرخ لەسەر وەسڵەکەیە
            Text('${storeQty(_total)} دینار',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: AppColors.brand)),
        ]),
      );

  /// بۆچی دوگمەکان ناچالاکن: چی ماوە بکرێت
  Widget _todo() => Padding(
        key: const Key('receive-todo'),
        padding: const EdgeInsetsDirectional.only(end: AppSpace.lg),
        child: Row(children: [
          Icon(Icons.info_outline_rounded, size: 18, color: _muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text('بڕی ${_item.name} بنووسە بۆ تۆمارکردن',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _muted, fontWeight: FontWeight.w700, fontSize: AppText.md)),
          ),
        ]),
      );

  /// 🧾 وەسڵەکە لە کۆمپیوتەر: کەرەستەکان، ئەوەی ئێستا دەنووسرێت، کۆی نرخ و زانیاریی وەسڵ
  Widget _receiptPanel(int count, Widget fields) => Container(
        key: const Key('receive-panel'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: const BoxDecoration(gradient: AppColors.gradient),
            child: Row(children: [
              const Icon(Icons.receipt_long_rounded, color: AppColors.goldSoft, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('وەسڵەکە',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  Text(count == 0 ? 'هێشتا بەتاڵە' : '$count کەرەستە',
                      style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: AppText.sm)),
                ]),
              ),
              if (_total > 0)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('${storeQty(_total)} دینار',
                        key: const Key('receive-total'),
                        style: const TextStyle(
                            color: AppColors.goldSoft, fontWeight: FontWeight.w900, fontSize: AppText.h2)),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 8, 10),
            child: count == 0
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      Icon(Icons.shopping_basket_outlined, color: _muted, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('کەرەستە هەڵبژێرە و بڕەکەی بنووسە؛ لێرە دەردەکەوێت.',
                            style: TextStyle(color: _muted, fontWeight: FontWeight.w700, fontSize: AppText.sm)),
                      ),
                    ]),
                  )
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (_lines.isNotEmpty) Column(key: const Key('receive-lines'), children: _lineRows()),
                    if (_q != null) _lineRow(_item, _q!, _c, draft: true),
                  ]),
          ),
          Divider(height: 1, color: AppColors.line),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('زانیاریی وەسڵ (ئارەزوومەندانە)',
                  style: TextStyle(color: _muted, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              const SizedBox(height: 10),
              fields,
            ]),
          ),
        ]),
      );

  List<Widget> _lineRows() => [
        for (final (i, (it, q, cost)) in _lines.indexed) _lineRow(it, q, cost, index: i),
      ];

  /// هێڵێکی وەسڵ: دەستلێدان = دەستکاری؛ [draft] = ئەوەی ئێستا دەنووسرێت
  Widget _lineRow(StoreItem it, num q, num? cost, {int? index, bool draft = false}) => InkWell(
        key: index == null ? const Key('receive-line-draft') : Key('receive-line-$index'),
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: draft || _busy ? null : () => _editLine(index!),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Icon(_itemIcon(it), size: 18, color: AppColors.brand),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(it.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
                Text('${storeQty(q)} ${it.unit}${cost == null ? '' : ' • ${storeQty(cost)} دینار'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _muted, fontWeight: FontWeight.w700, fontSize: AppText.sm)),
              ]),
            ),
            if (draft)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Text('ئێستا دەینووسیت',
                    style: TextStyle(color: AppColors.brand, fontWeight: FontWeight.w800, fontSize: AppText.xs)),
              )
            else
              IconButton(
                key: Key('receive-line-remove-$index'),
                tooltip: 'لابردن',
                visualDensity: VisualDensity.compact,
                onPressed: _busy ? null : () => setState(() => _lines.removeAt(index!)),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
          ]),
        ),
      );

  /// هەنگاوێک: ژمارە، ناونیشان و ناوەڕۆک لەناو کارتێکدا
  Widget _step(int n, String title, {required Widget child, String? trailing}) =>
      StoreStep(n, title, trailing: trailing, margin: const EdgeInsets.only(top: 12), child: child);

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
                child: Text('${storeQty(_linesCost)} د.',
                    style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.brand)),
              ),
          ]),
          const SizedBox(height: 4),
          ..._lineRows(),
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
    text: widget.item == null ? '' : numText(widget.item!.minQty),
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
    final life = parseWhole(_life.text);
    if (_life.text.trim().isNotEmpty && (life == null || life < 1 || life > 3650)) {
      return setState(() => _err = 'ماوەی بەکارهێنان دەبێت ژمارەیەک بێت لە 1 تا 3650 ڕۆژ');
    }
    final min = _min.text.trim().isEmpty ? 0 : parseNum(_min.text);
    if (min == null) return setState(() => _err = 'بڕی ئاگادارکردنەوە ژمارە نییە');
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
        min: min,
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
              inputFormatters: decimalInput,
              decoration: storeInput('ئاگادارم بکەرەوە کە کەمتر بوو لە'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      ProSwitchTile(
        icon: Icons.local_gas_station_rounded,
        color: _fuelC,
        value: _fuel,
        onChanged: _busy ? null : (v) => setState(() => _fuel = v),
        title: 'سووتەمەنییە (گاز)',
        subtitle: 'بە ئۆتۆمبێل دەدرێت و لەگەڵ کیلۆمەتر تۆمار دەکرێت',
      ),
      if (!_fuel) ...[
        TextField(
          key: const Key('item-life'),
          controller: _life,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          inputFormatters: wholeInput,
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
        ProSwitchTile(
          icon: _active ? Icons.check_circle_rounded : Icons.pause_circle_rounded,
          value: _active,
          onChanged: _busy ? null : (v) => setState(() => _active = v),
          title: _active ? 'چالاکە' : 'ناچالاکە',
          subtitle: 'ناچالاک لە لیستی مەخزەن و داندا دەرناکەوێت',
        ),
      if (_err != null) storeError(_err!),
    ],
  );
}

// ── سەرپەرشتیار: بەرپرسانی مەخزەن (لە لیستی ئیدارە) ──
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
              style: TextStyle(fontSize: AppText.sm, color: k.hasAccount ? _muted : AppColors.hiVisText),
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
