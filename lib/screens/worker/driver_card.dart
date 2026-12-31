// lib/screens/worker/driver_card.dart
//
// 🚛 کارتی «ئۆتۆمبێلەکەم» لە پەڕەی سەرەکی شۆفێر: ناوەکەی، گەڕەکەکانی ئەمڕۆ و چەندی کۆڵانەکانی تەواو بووە،
// QR بۆ گاز، و کۆڵانە ماوەکان. «وردەکاری» هەموو پەڕەی ئۆتۆمبێلەکە دەکاتەوە.
// گەڕەک دیاری نەکراوە = تەنها ناو و QR.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../services/attendance_service.dart';
import '../../services/duty_service.dart';
import '../../services/neighborhood_service.dart';
import '../../services/ops_service.dart';
import '../../services/server_clock.dart';
import '../../services/street_coverage.dart';
import '../../services/vehicle_zones.dart';
import '../../theme.dart';
import '../../widgets/app_sheet.dart' show WideBody;
import '../../widgets/home_kit.dart';
import '../../widgets/min_box.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/pro_ui.dart';
import '../../widgets/refresh_bus.dart';
import '../admin/vehicle_coverage_screen.dart';
import 'my_vehicles_tab.dart';

/// ئۆتۆمبێلەکانی شۆفێر: هی خۆی، و ئەوەی ئەمڕۆ لەجیاتی هی خۆی بەکاریدەهێنێت (ئاڵوگۆڕی پەسەندکراو)
class MyCars {
  const MyCars([this.mine = const [], this.today]);

  final List<Vehicle> mine;

  /// گازی ئەمڕۆ لەسەر ئەمە تۆمار دەکرێت
  final Vehicle? today;

  bool get any => mine.isNotEmpty || today != null;
  List<Vehicle> get all => [?today, ...mine.where((v) => v.id != today?.id)];
}

/// کۆڵانەکانی ئەمڕۆ: گەڕەکەکان، چەند کۆڵان هەیە و چەندی ماوە
class DriverStreets {
  const DriverStreets({required this.shift, required this.hoods, required this.total, required this.left});

  final String shift;
  final List<String> hoods;
  final int total, left;

  int get done => total - left;

  /// null = هیچ گەڕەکێک بۆ ئەم ئۆتۆمبێلە دیاری نەکراوە
  static Future<DriverStreets?> load(Vehicle v, String? shift) async {
    final zones = [for (final z in await VehicleZoneService.all()) if (z.vehicleId == v.id) z];
    if (zones.isEmpty) return null;
    // لە کاردا نییە: یەکەم شەفتی ئۆتۆمبێلەکە
    final key = zones.any((z) => z.shift == shift) ? shift! : zones.first.shift;
    final names = {for (final z in zones) if (z.shift == key) z.hood};
    final today = ServerClock.now();
    final (hoods, streets) = await (NeighborhoodService.load(), StreetService.load()).wait;
    // بێ ئینتەرنێت: ژمارەکان بێ ڕێڕەو هەڵە دەبن، بۆیە هەڵەکە دەڕوات بۆ کارتەکە
    final track = v.driverId == null ? const <TrackPoint>[] : await AttendanceService.workerTrack(v.driverId!, today);
    final (rules, marks) = await (StreetRuleService.rules(), StreetRuleService.marks(v.id, today)).wait;
    final r = computeCoverage(
      streets: streets,
      track: [for (final p in track) if ((p.accuracy ?? 0) <= 60) LatLng(p.lat, p.lng)],
      hoods: [for (final h in hoods) if (names.contains(h.name)) h],
      rules: rules,
      manual: marks,
    );
    return DriverStreets(
      shift: key,
      hoods: names.toList(),
      total: {for (final p in r.pieces) '${p.hood}|${p.street}'}.length,
      left: r.missingStreets.length,
    );
  }
}

class DriverCard extends StatefulWidget {
  const DriverCard({super.key, required this.cars, this.shift, required this.onQr, required this.onMore});

  final MyCars cars;

  /// ئەو شەفتەی ئێستا لە کاردایە
  final String? shift;
  final VoidCallback onQr, onMore;

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<DriverStreets?> Function(Vehicle v, String? shift) loader = DriverStreets.load;

  @override
  State<DriverCard> createState() => _DriverCardState();
}

class _DriverCardState extends State<DriverCard> with RefreshOn {
  DriverStreets? _streets;
  Timer? _tick;

  /// ئەوەی ئەمڕۆ لێیدەخوڕێت
  Vehicle get _car => widget.cars.today ?? widget.cars.mine.first;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    // لە کاتی کاردا هەرچەندە زیاتر بڕوات، زیاتر سەوز دەبێت
    _tick = Timer.periodic(const Duration(minutes: 5), (_) {
      if (_streets != null && DutyService.instance.active) unawaited(_load());
    });
  }

  @override
  void didUpdateWidget(DriverCard old) {
    super.didUpdateWidget(old);
    final was = old.cars.today ?? old.cars.mine.firstOrNull;
    if (was?.id != _car.id || old.shift != widget.shift) {
      if (was?.id != _car.id) _streets = null;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  void onRefreshAll() => _load();

  Future<void> _load() async {
    final car = _car;
    try {
      final r = await DriverCard.loader(car, widget.shift);
      if (mounted && car.id == _car.id) setState(() => _streets = r);
    } catch (e) {
      debugPrint('⚠️ driver streets: $e'); // بێ ئینتەرنێت: ئەوەی پێشوو دەمێنێتەوە
    }
  }

  @override
  Widget build(BuildContext context) {
    final car = _car, today = widget.cars.today, r = _streets;
    final more = widget.cars.all.length > 1;
    return HomeCard(top: 2, children: [
      HomeHead(
        Icons.local_shipping_rounded,
        more ? 'ئۆتۆمبێلەکانم' : 'ئۆتۆمبێلەکەم',
        more: 'وردەکاری',
        moreKey: const Key('driver-more'),
        onMore: widget.onMore,
      ),
      Row(children: [
        ProIcon(Icons.local_shipping_rounded, color: AppColors.brand, size: 46, solid: true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(car.label, style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, height: 1.3)),
            if (today != null)
              Text('ئەمڕۆ ئەمە بەکاردێنیت',
                  style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, color: AppColors.fg(AppColors.warn)))
            else if (r == null && more)
              Text(widget.cars.all.skip(1).map((v) => v.name).join('، '),
                  style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, color: AppColors.muted)),
            if (r != null)
              Text('${r.hoods.length > 1 ? 'گەڕەکەکانی' : 'گەڕەکی'} ئەمڕۆ: ${r.hoods.join('، ')}',
                  style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, color: AppColors.muted)),
          ]),
        ),
      ]),
      if (r != null && r.total > 0) ...[
        const SizedBox(height: 12),
        Row(children: [
          const Expanded(
              child: Text('کۆڵانەکانی ئەمڕۆ', style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w800))),
          Text('${r.done} لە ${r.total}',
              key: const Key('driver-streets'),
              style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w900, color: AppColors.fg(AppColors.present))),
        ]),
        const SizedBox(height: 6),
        ProMeter(r.done / r.total, color: AppColors.present, height: 9),
      ],
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
            child: _Soft(
                key: const Key('driver-qr'),
                label: 'QR بۆ گاز',
                icon: Icons.qr_code_2_rounded,
                color: AppColors.fuel,
                onTap: widget.onQr)),
        if (r != null) ...[
          const SizedBox(width: 8),
          Expanded(
              child: _Soft(
                  key: const Key('driver-left'),
                  label: 'کۆڵانە ماوەکان',
                  icon: Icons.signpost_rounded,
                  color: AppColors.brand,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => VehicleCoverageScreen(vehicle: car, shift: r.shift, isAdmin: false))))),
        ],
      ]),
    ]);
  }
}

/// دوگمەیەکی کاڵ
class _Soft extends StatelessWidget {
  const _Soft({super.key, required this.label, required this.icon, required this.color, required this.onTap});

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: .11),
        borderRadius: BorderRadius.circular(AppRadius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: MinBox(
            height: 48,
            child: Center(
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(children: [
                    Icon(icon, size: 20, color: AppColors.onTint(color)),
                    const SizedBox(width: 6),
                    Text(label,
                        style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w800, color: AppColors.onTint(color))),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// «وردەکاری»: QR و هەموو زانیارییەکانی ئۆتۆمبێلەکانم
class MyVehiclesScreen extends StatefulWidget {
  const MyVehiclesScreen({super.key, required this.cars, required this.onRefresh});

  final ValueNotifier<MyCars> cars;
  final Future<void> Function() onRefresh;

  @override
  State<MyVehiclesScreen> createState() => _MyVehiclesScreenState();
}

class _MyVehiclesScreenState extends State<MyVehiclesScreen> {
  int? _selected;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: ValueListenableBuilder(
          valueListenable: widget.cars,
          builder: (_, cars, _) => Scaffold(
            backgroundColor: AppColors.wash,
            appBar: ProBar(title: ProBarTitle(cars.all.length > 1 ? 'ئۆتۆمبێلەکانم' : 'ئۆتۆمبێلەکەم')),
            body: WideBody(
              maxWidth: 760,
              child: MyVehiclesTab(
                vehicles: cars.mine,
                selected: _selected,
                today: cars.today,
                onPick: (id) => setState(() => _selected = id),
                onRefresh: widget.onRefresh,
              ),
            ),
          ),
        ),
      );
}
