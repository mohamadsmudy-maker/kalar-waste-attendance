// lib/screens/supervisor_home.dart
//
// 👷‍♂️ دوگمەکانی پەڕەی سەرەکی چاودێر: مۆڵەت، داواکاری، کەرەستەی لای من و گۆڕینی ئۆتۆمبێل،
// بە ژمارەی ئەوەی چاوەڕێی بڕیاری ئەوە.
import 'package:flutter/material.dart';

import '../services/attendance_service.dart';
import '../services/store_lot_service.dart';
import '../theme.dart';
import '../widgets/home_kit.dart';
import '../widgets/refresh_bus.dart';
import 'attendance_widgets.dart';
import 'vehicle_swap_screen.dart' show SwapApi;

class SupervisorTiles extends StatefulWidget {
  const SupervisorTiles({super.key, required this.parts, required this.onOpen});

  /// کام بەشانە دیارن (هەمان کلیلەکانی مێنیوی ☰)
  final Set<String> parts;
  final Future<void> Function(String part) onOpen;

  /// بۆ تاقیکردنەوە: ژمارەی ئەو مۆڵەتانەی چاوەڕێی چاودێرن
  @visibleForTesting
  static Future<int> Function() leavesLoader =
      () async => (await AttendanceService.leaves(pendingOnly: true, checker: true)).length;

  @override
  State<SupervisorTiles> createState() => _SupervisorTilesState();
}

class _SupervisorTilesState extends State<SupervisorTiles> with RefreshOn {
  int _leaves = 0, _swaps = 0, _items = 0;

  @override
  void onRefreshAll() => _load();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() => Future.wait([
        _one(SupervisorTiles.leavesLoader, (n) => _leaves = n),
        _one(() async => (await SwapApi.list()).where((s) => s.pending && s.canDecide).length, (n) => _swaps = n),
        _one(
            () async => (await LotApi.list(days: 1))
                .where((l) => l.mine && l.open && l.remaining > 0)
                .fold<int>(0, (a, l) => a + l.remaining),
            (n) => _items = n),
      ]);

  Future<void> _one(Future<int> Function() load, void Function(int n) use) async {
    try {
      final n = await load();
      if (mounted) setState(() => use(n));
    } catch (e) {
      debugPrint('⚠️ supervisor home: $e'); // بێ ئینتەرنێت: ژمارەی پێشوو دەمێنێتەوە
    }
  }

  @override
  Widget build(BuildContext context) => HomePairs([
        for (final (part, icon, color, title, sub, count) in [
          (
            'leaves',
            Icons.event_busy_rounded,
            const Color(0xFF2B57A8),
            'مۆڵەتەکان',
            _leaves > 0 ? 'چاوەڕێی بڕیارت' : 'داواکانی تیمەکەم',
            _leaves
          ),
          ('requests', Icons.person_add_alt_1_rounded, attBlue, 'داواکارییەکان', 'زیادکردن و لابردن', 0),
          (
            'lots',
            Icons.inventory_2_rounded,
            AppColors.brandDeep,
            'کەرەستەی لای من',
            _items > 0 ? '$_items دانە ماوە' : 'بۆ دابەشکردن',
            0
          ),
          (
            'swaps',
            Icons.car_crash_rounded,
            const Color(0xFF4B3F8F),
            'گۆڕینی ئۆتۆمبێل',
            _swaps > 0 ? 'چاوەڕێی پەسەندکردن' : 'ئۆتۆمبێلی لەکارکەوتوو',
            _swaps
          ),
          ('store', Icons.warehouse_rounded, AppColors.fuel, 'مەخزەن', 'دان و هاتنی کەرەستە', 0),
          ('workshop', Icons.car_repair_rounded, const Color(0xFF2F4A5C), 'وەرشە', 'چاککردنەوەی ئۆتۆمبێلەکان', 0),
        ])
          if (widget.parts.contains(part))
            HomeTile(
              key: Key('home-$part'),
              icon: icon,
              color: color,
              title: title,
              sub: sub,
              count: count,
              onTap: () async {
                await widget.onOpen(part);
                if (mounted) await _load();
              },
            ),
      ]);
}
