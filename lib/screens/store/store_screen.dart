// lib/screens/store/store_screen.dart
//
// 📦 مەخزەن: کەرەستە (بڕی ماوە)، ئۆتۆمبێلەکان (کیلۆمەتر و گاز)، مێژوو.
// دوگمەی سەرەکی «دان»: QR ـی باجی کرێکار یان ستیکەری ئۆتۆمبێل دەخوێنێتەوە.
import 'package:flutter/material.dart';

import '../../services/file_export.dart';
import '../../services/store_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import 'store_issue_screen.dart';

const _deep = AppColors.brandDeep;
const _bg = Color(0xFFF1F4F2);
const _line = Color(0xFFE2E9E5);
const _muted = AppColors.muted;
const _gold = AppColors.gold;
const _fuelC = Color(0xFFB7791F);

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
  const StoreScreen({super.key, this.admin = false, this.preview});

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
  }

  Future<void> _issue({StoreTarget? to, StoreItem? item}) async {
    final items = _items;
    if (items == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => StoreIssueScreen(items: items, target: to, item: item),
      ),
    );
    if (changed == true) _load();
  }

  Future<void> _receive([StoreItem? item]) async {
    final items = (_items ?? const <StoreItem>[]).where((i) => i.active).toList();
    if (items.isEmpty) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ReceiveSheet(items: items, initial: item),
    );
    if (ok == true && mounted) {
      attSnack(context, 'هاتنی کەرەستە تۆمار کرا ✅');
      _load();
    }
  }

  Future<void> _odometer(StoreVehicle v) async {
    final c = TextEditingController(text: v.odometer?.toString() ?? '');
    final km = await showDialog<int>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('کیلۆمەتری ${v.label}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'ئەو ژمارەیەی ئێستا لەسەر کیلۆمەتری ئۆتۆمبێلەکە دەیبینیت بنووسە. '
                'دوای ئەوە ئەپەکە خۆی کیلۆمەترەکە زیاد دەکات بەپێی ڕۆیشتنی شۆفێرەکەی.',
                style: TextStyle(fontSize: 13, height: 1.5, color: _muted),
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

  Future<void> _stickers() async {
    final list = _vehicles;
    if (list == null || list.isEmpty) return;
    try {
      final bytes = await VehicleStickerPdf.build(list);
      final saved = await exportFile(bytes, 'vehicle_qr.pdf', mime: 'application/pdf', subject: 'ستیکەری ئۆتۆمبێل');
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا: $saved');
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    }
  }

  Future<void> _keepers() async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _KeepersSheet(),
    );
  }

  Future<void> _itemEdit([StoreItem? it]) async {
    final ok = await showModalBottomSheet<bool>(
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
        child: AlertDialog(
          title: Text('ژماردنی ${it.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'بەپێی سیستەم: ${storeQty(it.onHand)} ${it.unit}. ئەوەی بەڕاستی لە مەخزەندایە بنووسە.',
                style: const TextStyle(color: _muted, height: 1.5),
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
              child: const Text('ڕاستکردنەوە'),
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
      attSnack(context, r == 'ok' ? 'بڕەکە ڕاست کرایەوە ✅' : StoreService.message(r), ok: r == 'ok' || r == 'same');
      if (r == 'ok') _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _giveBack(StoreMove m) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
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
    final v = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(it.name, style: const TextStyle(fontWeight: FontWeight.w900)),
                subtitle: Text('ماوە: ${storeQty(it.onHand)} ${it.unit}'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.outbox_rounded),
                title: const Text('دان'),
                onTap: () => Navigator.pop(ctx, 'out'),
              ),
              ListTile(
                leading: const Icon(Icons.move_to_inbox_rounded),
                title: const Text('هاتن (داخلکردن)'),
                onTap: () => Navigator.pop(ctx, 'in'),
              ),
              ListTile(
                leading: const Icon(Icons.history_rounded),
                title: const Text('مێژوو'),
                onTap: () => Navigator.pop(ctx, 'hist'),
              ),
              ListTile(
                leading: const Icon(Icons.edit_rounded),
                title: const Text('دەستکاری'),
                onTap: () => Navigator.pop(ctx, 'edit'),
              ),
              if (widget.admin)
                ListTile(
                  leading: const Icon(Icons.fact_check_rounded),
                  title: const Text('ژماردن و ڕاستکردنەوە'),
                  onTap: () => Navigator.pop(ctx, 'count'),
                ),
            ],
          ),
        ),
      ),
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
            builder: (_) => _HistoryPage(
              title: it.name,
              loader: () => StoreService.history(item: it.id),
            ),
          ),
        );
      case 'edit':
        _itemEdit(it);
      case 'count':
        _count(it);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 3,
        child: Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            backgroundColor: _deep,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: const Text('مەخزەن', style: TextStyle(fontWeight: FontWeight.w900)),
            actions: [
              if (widget.admin)
                IconButton(
                  tooltip: 'بەرپرسانی مەخزەن',
                  onPressed: _keepers,
                  icon: const Icon(Icons.manage_accounts_rounded),
                ),
              PopupMenuButton<String>(
                onSelected: (v) => switch (v) {
                  'item' => _itemEdit(),
                  'stickers' => _stickers(),
                  _ => _load(),
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'item', child: Text('کەرەستەی نوێ')),
                  PopupMenuItem(value: 'stickers', child: Text('ستیکەری QR بۆ ئۆتۆمبێلەکان (PDF)')),
                  PopupMenuItem(value: 'reload', child: Text('نوێکردنەوە')),
                ],
              ),
            ],
            bottom: const TabBar(
              indicatorColor: _gold,
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white60,
              labelStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              tabs: [
                Tab(text: 'کەرەستە'),
                Tab(text: 'ئۆتۆمبێل'),
                Tab(text: 'مێژوو'),
              ],
            ),
          ),
          body: _error
              ? attErrorView('نەتوانرا بار بکرێت', _load)
              : _items == null
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(children: [_stockTab(), _vehicleTab(), _historyTab()]),
          bottomNavigationBar: _items == null
              ? null
              : SafeArea(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    decoration: const BoxDecoration(
                      color: Colors.white,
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
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              ),
                              onPressed: () => _issue(),
                              icon: const Icon(Icons.qr_code_scanner_rounded, color: _gold),
                              label: const Text('دان', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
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
                                foregroundColor: _deep,
                                side: const BorderSide(color: _deep, width: 1.4),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              ),
                              onPressed: () => _receive(),
                              icon: const Icon(Icons.move_to_inbox_rounded),
                              label: const Text('هاتن', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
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
        final side = c.maxWidth > 860 ? (c.maxWidth - 820) / 2 : 12.0;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: side),
          child: child,
        );
      },
    ),
  );

  // ── کەرەستە ──
  Widget _stockTab() {
    final items = _items!;
    final fuel = items.where((i) => i.fuel && i.active).toList();
    final rest = items.where((i) => !i.fuel || !i.active).toList();
    final low = items.where((i) => i.low).length;
    return _wrap(
      ListView(
        padding: const EdgeInsets.only(top: 14, bottom: 24),
        children: [
          for (final f in fuel) ...[_FuelHero(item: f, onTap: () => _itemMenu(f)), const SizedBox(height: 12)],
          if (low > 0)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: attRed),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$low کەرەستە کەمە یان نەماوە',
                      style: const TextStyle(color: attRed, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 260,
              mainAxisExtent: 128,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
            ),
            itemCount: rest.length,
            itemBuilder: (_, i) => _ItemTile(item: rest[i], onTap: () => _itemMenu(rest[i])),
          ),
        ],
      ),
    );
  }

  // ── ئۆتۆمبێل ──
  Widget _vehicleTab() {
    final list = _vehicles!;
    final fuel = _items!.where((i) => i.fuel && i.active).firstOrNull;
    if (list.isEmpty) {
      return const Center(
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
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) => _VehicleCard(
          v: list[i],
          onFuel: fuel == null
              ? null
              : () => _issue(
                  to: StoreTarget.vehicle(list[i].id, list[i].name, sub: list[i].plate ?? ''),
                  item: fuel,
                ),
          onKm: () => _odometer(list[i]),
          onHistory: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => _HistoryPage(
                title: list[i].label,
                loader: () => StoreService.history(vehicle: list[i].id),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── مێژوو ──
  Widget _historyTab() {
    final list = _moves!;
    if (list.isEmpty) {
      return const Center(
        child: Text('هێشتا هیچ جوڵەیەک نییە. بە «هاتن» کەرەستە داخلی مەخزەن بکە.', style: TextStyle(color: _muted)),
      );
    }
    return _wrap(
      ListView.builder(
        padding: const EdgeInsets.only(top: 10, bottom: 24),
        itemCount: list.length,
        itemBuilder: (_, i) => MoveTile(m: list[i], onReturn: list[i].returnable ? () => _giveBack(list[i]) : null),
      ),
    );
  }
}

// ═════════════════════════ بەشەکان ═════════════════════════

class _FuelHero extends StatelessWidget {
  const _FuelHero({required this.item, required this.onTap});
  final StoreItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cap = item.inQty <= 0 ? 0.0 : (item.onHand / item.inQty).clamp(0, 1).toDouble();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [Color(0xFF06221A), _deep, Color(0xFF14503A)],
            ),
          ),
          child: Row(
            children: [
              // تانکی گاز
              Container(
                width: 46,
                height: 96,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white38, width: 1.4),
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: cap == 0 ? .02 : cap,
                    child: Container(
                      decoration: BoxDecoration(
                        color: item.low ? attRed : _gold,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.local_gas_station_rounded, color: _gold, size: 20),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            item.name,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                        ),
                        if (item.low) const _Badge('کەمە', attRed),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: storeQty(item.onHand),
                            style: const TextStyle(
                              fontFamily: AppTheme.display,
                              fontSize: 38,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          TextSpan(
                            text: '  ${item.unit} ماوە',
                            style: const TextStyle(color: Colors.white70, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'ئەم مانگە دراوە: ${storeQty(item.monthOut)} ${item.unit}'
                      '${item.avgPrice == null ? '' : '  •  نرخی ${item.unit}: ${storeQty(item.avgPrice!)} د'}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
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
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
    child: Text(
      text,
      style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
    ),
  );
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.onTap});
  final StoreItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final out = item.onHand <= 0;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: item.low ? attRed.withValues(alpha: .45) : _line),
          ),
          child: Opacity(
            opacity: item.active ? 1 : .5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                    ),
                    if (!item.active)
                      const _Badge('ناچالاک', _muted)
                    else if (out)
                      const _Badge('نەماوە', attRed)
                    else if (item.low)
                      const _Badge('کەمە', _fuelC),
                  ],
                ),
                const Spacer(),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: storeQty(item.onHand),
                        style: TextStyle(
                          fontFamily: AppTheme.display,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: out ? attRed : AppColors.ink,
                        ),
                      ),
                      TextSpan(
                        text: '  ${item.unit}',
                        style: const TextStyle(color: _muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Text(
                  'ئەم مانگە دراوە: ${storeQty(item.monthOut)}',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.v, required this.onFuel, required this.onKm, required this.onHistory});
  final StoreVehicle v;
  final VoidCallback? onFuel;
  final VoidCallback onKm, onHistory;

  @override
  Widget build(BuildContext context) {
    final p100 = v.per100;
    Widget stat(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, color: _muted)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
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
                decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.local_shipping_rounded, color: AppColors.brand),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    Text(
                      v.driver == null ? 'شۆفێری بۆ دانەنراوە' : 'شۆفێر: ${v.driver}',
                      style: TextStyle(fontSize: 12.5, color: v.driver == null ? attRed : _muted),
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
            borderRadius: BorderRadius.circular(14),
            onTap: onKm,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFF13221A), borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  const Icon(Icons.speed_rounded, color: _gold),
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
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontFamily: AppTheme.display,
                                    fontSize: 24,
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
          if (v.lastFuelAt != null) ...[
            const SizedBox(height: 8),
            Text(
              'دوایین گاز: ${storeQty(v.lastFuel ?? 0)} لیتر، ${_ago(v.lastFuelAt)}',
              style: const TextStyle(fontSize: 12, color: _muted),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 46,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _fuelC,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: onFuel,
              icon: const Icon(Icons.local_gas_station_rounded),
              label: const Text('گاز بدە', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

/// ڕیزێکی مێژوو
class MoveTile extends StatelessWidget {
  const MoveTile({super.key, required this.m, this.onReturn});
  final StoreMove m;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final (icon, color, sign, verb) = switch (m.kind) {
      'in' => (Icons.move_to_inbox_rounded, AppColors.present, '+', 'هات بۆ مەخزەن'),
      'return' => (Icons.assignment_return_rounded, attBlue, '+', 'گەڕایەوە لە ${m.worker ?? ''}'),
      'adjust' => (Icons.fact_check_rounded, _muted, m.qty > 0 ? '+' : '', 'ژماردن'),
      _ => (
        m.vehicleId != null ? Icons.local_shipping_rounded : Icons.person_rounded,
        _fuelC,
        '−',
        'درا بە ${m.vehicle ?? m.worker ?? ''}',
      ),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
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
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                Text(
                  [
                    storeDate(m.at),
                    if (m.odometer != null) '${storeQty(m.odometer!)} کم',
                    if (m.cost != null) '${storeQty(m.cost!)} دینار',
                    if (m.by.isNotEmpty) m.by,
                    if (m.note.isNotEmpty) m.note,
                    if (m.returned) 'گەڕاوەتەوە',
                  ].join('  •  '),
                  style: const TextStyle(fontSize: 11.5, color: _muted),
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
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: color),
              ),
              Text(m.unit, style: const TextStyle(fontSize: 11, color: _muted)),
              if (onReturn != null)
                TextButton(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                  onPressed: onReturn,
                  child: const Text('گەڕایەوە', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistoryPage extends StatelessWidget {
  const _HistoryPage({required this.title, required this.loader});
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
            return const Center(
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

/// شێوەی هاوبەشی پەنجەرەی خوارەوە
class StoreSheet extends StatelessWidget {
  const StoreSheet({super.key, required this.title, required this.children, this.busy = false});
  final String title;
  final List<Widget> children;
  final bool busy;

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
            constraints: const BoxConstraints(maxWidth: 560),
            child: Material(
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(color: _line, borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                    const SizedBox(height: 14),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

InputDecoration storeInput(String label, {String? suffix}) => InputDecoration(
  labelText: label,
  counterText: '',
  suffixText: suffix,
  filled: true,
  fillColor: const Color(0xFFF4F7F5),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
);

Widget storeError(String msg) => Container(
  margin: const EdgeInsets.only(top: 10),
  padding: const EdgeInsets.all(12),
  decoration: BoxDecoration(color: attRed.withValues(alpha: .08), borderRadius: BorderRadius.circular(14)),
  child: Row(
    children: [
      const Icon(Icons.error_outline_rounded, color: attRed, size: 20),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          msg,
          style: const TextStyle(color: attRed, fontWeight: FontWeight.w700),
        ),
      ),
    ],
  ),
);

// ── هاتنی کەرەستە ──
class _ReceiveSheet extends StatefulWidget {
  const _ReceiveSheet({required this.items, this.initial});
  final List<StoreItem> items;
  final StoreItem? initial;

  @override
  State<_ReceiveSheet> createState() => _ReceiveSheetState();
}

class _ReceiveSheetState extends State<_ReceiveSheet> {
  late StoreItem _item = widget.initial ?? widget.items.first;
  final _qty = TextEditingController(), _cost = TextEditingController(), _note = TextEditingController();
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _qty.dispose();
    _cost.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final q = num.tryParse(_qty.text.trim());
    if (q == null || q <= 0) return setState(() => _err = 'بڕەکە بنووسە');
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final r = await StoreService.receive(
        _item.id,
        q,
        cost: num.tryParse(_cost.text.replaceAll(',', '').trim()),
        note: _note.text,
      );
      if (!mounted) return;
      if (r == 'ok') return Navigator.pop(context, true);
      setState(() => _err = StoreService.message(r));
    } catch (e) {
      if (mounted) setState(() => _err = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StoreSheet(
    title: 'هاتنی کەرەستە بۆ مەخزەن',
    busy: _busy,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final it in widget.items)
            ChoiceChip(
              label: Text(it.name),
              selected: it.id == _item.id,
              showCheckmark: false,
              selectedColor: AppColors.mint,
              side: BorderSide(color: it.id == _item.id ? AppColors.brand : _line),
              labelStyle: TextStyle(fontWeight: it.id == _item.id ? FontWeight.w900 : FontWeight.w600),
              onSelected: _busy ? null : (_) => setState(() => _item = it),
            ),
        ],
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _qty,
        autofocus: true,
        enabled: !_busy,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: storeInput('بڕ', suffix: _item.unit),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _cost,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        decoration: storeInput('نرخی گشتی (بۆ ژماردنی تێچوو)', suffix: 'دینار'),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _note,
        enabled: !_busy,
        maxLength: 200,
        decoration: storeInput('تێبینی (بۆ نموونە: لە کوێوە هات)'),
      ),
      if (_err != null) storeError(_err!),
      const SizedBox(height: 12),
      SizedBox(
        height: 52,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _deep,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: _busy ? null : _save,
          child: _busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                )
              : const Text('تۆمارکردن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        ),
      ),
    ],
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
  late bool _fuel = widget.item?.fuel ?? false;
  late bool _active = widget.item?.active ?? true;
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _min.dispose();
    super.dispose();
  }

  Future<void> _save() async {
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
    busy: _busy,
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
      if (widget.item != null && widget.admin)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _active,
          onChanged: _busy ? null : (v) => setState(() => _active = v),
          title: const Text('چالاک'),
        ),
      if (_err != null) storeError(_err!),
      const SizedBox(height: 12),
      SizedBox(
        height: 52,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _deep,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: _busy ? null : _save,
          child: const Text('پاشەکەوتکردن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        ),
      ),
    ],
  );
}

// ── ئەدمین: بەرپرسانی مەخزەن ──
class _KeepersSheet extends StatefulWidget {
  const _KeepersSheet();

  @override
  State<_KeepersSheet> createState() => _KeepersSheetState();
}

class _KeepersSheetState extends State<_KeepersSheet> {
  List<(String, String, bool)>? _list;
  String? _err;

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

  @override
  Widget build(BuildContext context) => StoreSheet(
    title: 'بەرپرسانی مەخزەن',
    children: [
      const Text(
        'ئەو چاودێرانەی لێرە هەڵیاندەبژێریت دەتوانن کەرەستە داخل بکەن و بیدەن.',
        style: TextStyle(color: _muted, height: 1.5),
      ),
      const SizedBox(height: 8),
      if (_err != null) storeError(_err!),
      if (_list == null && _err == null)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        ),
      for (final (id, name, on) in _list ?? const <(String, String, bool)>[])
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
          value: on,
          onChanged: (v) async {
            final r = await StoreService.setKeeper(id, v);
            if (r == 'ok') {
              _load();
            } else if (mounted) {
              setState(() => _err = StoreService.message(r));
            }
          },
        ),
      if (_list != null && _list!.isEmpty) const Text('هیچ چاودێرێک نییە', style: TextStyle(color: _muted)),
    ],
  );
}
