// lib/screens/worker/my_vehicles_tab.dart
//
// 🚛 پەڕەی «ئۆتۆمبێلەکەم»ی شۆفێر (لە کارتی پەڕەی سەرەکییەوە: driver_card.dart).
// گاز و وەرشە تەنها QR ـی ئۆتۆمبێل قبوڵ دەکەن، بۆیە QR ـی هەر ئۆتۆمبێلێک کە لای شۆفێرەکەیە لێرەیە:
//   • هەموو ئۆتۆمبێلەکانی خۆی (ئەگەر زیاتر لە یەکی هەبێت، لە سەرەوە هەڵیدەبژێرێت)
//   • ئەوەی ئەمڕۆ بە پەسەندکراوی بەکاریدەهێنێت (ئاڵوگۆڕ)، تەنانەت ئەگەر ئۆتۆمبێلی خۆی نەبێت
import 'package:flutter/material.dart';

import '../../services/ops_service.dart';
import '../../theme.dart';
import '../../widgets/identity_qr.dart' show QrTile;
import '../../widgets/pro_frame.dart';
import '../../widgets/pro_ui.dart' show ProHint;
import '../admin/vehicles_tab.dart';
import '../workshop/vehicle_stats_screen.dart' show vehicleCode;

class MyVehiclesTab extends StatelessWidget {
  const MyVehiclesTab({
    super.key,
    required this.vehicles,
    required this.selected,
    required this.onPick,
    required this.onRefresh,
    this.today,
  });

  /// ئۆتۆمبێلەکانی خۆی
  final List<Vehicle> vehicles;
  final int? selected;
  final ValueChanged<int> onPick;
  final Future<void> Function() onRefresh;

  /// ئەوەی ئەمڕۆ لەجیاتی هی خۆی بەکاریدەهێنێت
  final Vehicle? today;

  @override
  Widget build(BuildContext context) {
    final v = vehicles.where((x) => x.id == selected).firstOrNull ?? vehicles.firstOrNull;
    final t = today;
    final top = [
      if (t != null)
        QrTile(
          inkKey: const Key('my-vehicle-today'),
          data: vehicleQrData(t.id),
          title: 'ئەمڕۆ ئۆتۆمبێلی ${t.name} بەکاردێنیت',
          text: 'بۆ گاز ئەم QR ـە نیشان بدە',
          code: vehicleCode(t.id),
          accent: AppColors.gold,
          onTap: () => showVehicleQr(context, t),
        ),
      if (vehicles.length > 1)
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in vehicles)
            ProPill(
              inkKey: Key('my-vehicle-pick-${x.id}'),
              icon: Icons.local_shipping_rounded,
              label: x.name,
              selected: x.id == v?.id,
              onTap: () => onPick(x.id),
            ),
        ]),
    ];
    if (v == null) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
          children: [
            ...top,
            const SizedBox(height: 14),
            const ProHint('ئەمە تەنها بۆ ئەمڕۆیە: هیچ ئۆتۆمبێلێک بە ناوی خۆتەوە نییە.'),
          ],
        ),
      );
    }
    return VehicleScreen(
      key: ValueKey('my-vehicle-${v.id}'),
      vehicle: v,
      embedded: true,
      onRefresh: onRefresh,
      header: top.isEmpty
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final w in top) Padding(padding: const EdgeInsets.only(bottom: 12), child: w),
            ]),
    );
  }
}
