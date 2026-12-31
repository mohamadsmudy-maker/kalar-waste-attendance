// lib/screens/store/store_home.dart
//
// 📦 کارتەکانی مەخزەن لە پەڕەی سەرەکی بەرپرسەکەی: دان، هاتن و گاز بە یەک دەستلێدان،
// ژمارەکانی ئەمڕۆ، و ئەوەی کەم بووە.
import 'package:flutter/material.dart';

import '../../services/server_clock.dart';
import '../../services/store_service.dart';
import '../../theme.dart';
import '../../widgets/home_kit.dart';
import '../../widgets/min_box.dart';
import '../../widgets/pro_ui.dart';
import '../../widgets/refresh_bus.dart';
import 'store_screen.dart';

typedef StoreHomeData = (List<StoreItem>, List<StoreVehicle>, List<StoreMove>);

class StoreHomeCards extends StatefulWidget {
  const StoreHomeCards({super.key, required this.onOpen});

  /// پەڕەیەک دەکاتەوە و چاوەڕێی گەڕانەوە دەکات
  final Future<void> Function(Widget page) onOpen;

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<StoreHomeData> Function() loader =
      () => (StoreService.stock(), StoreService.vehicles(), StoreService.history()).wait;

  @override
  State<StoreHomeCards> createState() => _StoreHomeCardsState();
}

class _StoreHomeCardsState extends State<StoreHomeCards> with RefreshOn {
  StoreHomeData? _data;

  @override
  void onRefreshAll() => _load();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await StoreHomeCards.loader();
      if (mounted) setState(() => _data = r);
    } catch (e) {
      debugPrint('⚠️ store home: $e'); // بێ ئینتەرنێت: ئەوەی پێشوو دەمێنێتەوە
    }
  }

  Future<void> _open(Widget page) async {
    await widget.onOpen(page);
    if (mounted) await _load();
  }

  /// هێشتا بار نەبووە: پەڕەی مەخزەن خۆی هەڵە و «دووبارە» پیشان دەدات
  Future<void> _issue() async {
    final d = _data;
    if (d == null) return _open(const StoreScreen());
    if (await openStoreIssue(context, d.$1, d.$2) && mounted) await _load();
  }

  Future<void> _receive() async {
    final d = _data;
    if (d == null) return _open(const StoreScreen());
    if (await openStoreReceive(context, d.$1, fuel: false) && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(top: 14),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _act(const Key('store-issue'), 'دان بە QR', Icons.qr_code_scanner_rounded, AppColors.hiVis, _issue, flex: 4),
            const SizedBox(width: 10),
            _act(const Key('store-receive'), 'هاتن', Icons.move_to_inbox_rounded, AppColors.fill(AppColors.brand), _receive),
            const SizedBox(width: 10),
            _act(const Key('store-fuel'), 'گاز', Icons.local_gas_station_rounded, AppColors.gold,
                () => _open(const StoreScreen(fuelOnly: true)),
                fg: const Color(0xFF1B1405)),
          ]),
        ),
      ),
      if (d != null) ...[_today(d), _low(d.$1)],
    ]);
  }

  Widget _act(Key key, String label, IconData icon, Color color, VoidCallback onTap, {Color fg = Colors.white, int flex = 3}) =>
      Expanded(
        flex: flex,
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: key,
            onTap: onTap,
            child: MinBox(
              height: 92,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, color: fg, size: 30),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: TextStyle(color: fg, fontSize: AppText.lg, fontWeight: FontWeight.w900)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _today(StoreHomeData d) {
    final (items, _, moves) = d;
    final now = ServerClock.now();
    bool today(StoreMove m) => m.at.year == now.year && m.at.month == now.month && m.at.day == now.day;
    final fuel = {for (final i in items) if (i.fuel) i.name};
    final list = moves.where(today).toList();
    int count(String kind) => list.where((m) => m.kind == kind && !fuel.contains(m.item)).length;
    final liters = list.where((m) => m.kind == 'out' && fuel.contains(m.item)).fold<num>(0, (a, m) => a + m.qty);
    // سێرڤەر تەنها دوایین جوڵەکان دەنێرێت: ئەگەر هەموویان هی ئەمڕۆن، لەوانەیە زیاتر هەبێت
    final more = moves.length >= 150 && list.length == moves.length ? '+' : '';
    return HomeCard(
      inkKey: const Key('store-today'),
      onTap: () => _open(const StoreScreen(initialTab: 1)),
      children: [
        const HomeHead(Icons.today_rounded, 'ئەمڕۆ', more: 'مێژوو'),
        HomeCounts([
          ('${count('out')}$more', 'دان', AppColors.present),
          ('${count('in')}$more', 'هاتن', AppColors.leave),
          ('${storeQty(liters)}$more', 'لیتر گاز', AppColors.fuel),
        ]),
      ],
    );
  }

  Widget _low(List<StoreItem> items) {
    // ئەوەی هێشتا هەرگیز نەهاتووە، کەم نەبووە
    bool came(StoreItem i) => i.active && (i.inQty > 0 || i.onHand > 0);
    final low = items.where((i) => !i.fuel && i.low && came(i)).toList()
      ..sort((a, b) => storeLevel(a).compareTo(storeLevel(b)));
    final tank = items.where((i) => i.fuel && came(i)).firstOrNull;
    return HomeCard(
      inkKey: const Key('store-low'),
      onTap: () => _open(const StoreScreen()),
      border: low.isEmpty ? null : AppColors.absent.withValues(alpha: .35),
      children: [
        const HomeHead(Icons.warehouse_rounded, 'ئەوەی کەمە', more: 'هەموو مەخزەن'),
        if (low.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('هیچ کەرەستەیەک کەم نییە',
                style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, color: AppColors.fg(AppColors.present))),
          ),
        for (final i in low.take(4))
          _line(i.name, i, switch (i) {
            _ when i.onHand <= 0 => ('نەماوە', AppColors.absent),
            _ when i.onHand * 2 <= i.minQty => ('زۆر کەمە', AppColors.absent),
            _ => ('کەمە', AppColors.fuel),
          }),
        if (low.length > 4)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('و ${low.length - 4} کەرەستەی تر',
                style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, color: AppColors.muted)),
          ),
        if (tank != null)
          _line('گازی تانکی', tank, ('${(storeLevel(tank) * 100).round()}٪', tank.low ? AppColors.absent : AppColors.fuel)),
      ],
    );
  }

  Widget _line(String name, StoreItem i, (String, Color) tag) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(name, style: const TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w800))),
            Text('${storeQty(i.onHand)} ${i.unit}', style: const TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            ProTag(tag.$1, color: tag.$2),
          ]),
          const SizedBox(height: 6),
          ProMeter(storeLevel(i), color: tag.$2, height: 7),
        ]),
      );
}
