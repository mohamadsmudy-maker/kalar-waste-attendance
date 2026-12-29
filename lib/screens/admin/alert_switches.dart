// lib/screens/admin/alert_switches.dart
//
// 🔔 سویچی ئاگادارکردنەوەکانی ئەم ئامێرە، بە گرووپ (داواکاری، سەر کار، ئۆتۆمبێل، کورتەکان).
// لە «ڕێکخستنەکانی ئەپ» و «کۆنترۆڵ» دا هەمان شتە، بۆیە یەک جار لێرە نووسراوە.
import 'package:flutter/material.dart';

import '../../services/admin_tools.dart' show AdminAlerts;
import '../../widgets/pro_ui.dart';

class AlertSwitches extends StatelessWidget {
  const AlertSwitches({super.key, required this.off, required this.onChanged});

  /// جۆرە کوژێنراوەکان
  final Set<String> off;
  final void Function(Iterable<String> kinds, bool on) onChanged;

  static const _groups = <(IconData, String, List<String>)>[
    (Icons.inbox_rounded, 'داواکارییەکان', ['requests', 'leaves', 'overtime', 'accounts', 'devices', 'faces', 'complaints', 'staff_complaints']),
    (Icons.location_on_rounded, 'سەر کار', ['not_submitted', 'field']),
    (Icons.local_shipping_rounded, 'ئۆتۆمبێل و بەڵگەنامە', ['repairs', 'expiring']),
    (Icons.insights_rounded, 'کورتەکان', ['weekly', 'monthly']),
  ];

  static IconData icon(String kind) => switch (kind) {
        'accounts' => Icons.person_add_alt_1_rounded,
        'devices' => Icons.phonelink_setup_rounded,
        'requests' => Icons.move_to_inbox_rounded,
        'leaves' => Icons.event_busy_rounded,
        'overtime' => Icons.more_time_rounded,
        'faces' => Icons.face_rounded,
        'complaints' => Icons.campaign_rounded,
        'staff_complaints' => Icons.record_voice_over_rounded,
        'repairs' => Icons.build_circle_rounded,
        'field' => Icons.gps_not_fixed_rounded,
        'expiring' => Icons.badge_rounded,
        'weekly' => Icons.date_range_rounded,
        'monthly' => Icons.calendar_month_rounded,
        _ => Icons.assignment_late_rounded,
      };

  /// هەموو گرووپەکان؛ جۆرێکی نوێ کە هێشتا گرووپی نییە لە کۆتاییدا دەردەکەوێت
  List<(IconData, String, List<String>)> get _all {
    final known = {for (final g in _groups) ...g.$3};
    final rest = [for (final k in AdminAlerts.groups.keys) if (!known.contains(k)) k];
    return [
      for (final (i, t, kinds) in _groups) (i, t, [for (final k in kinds) if (AdminAlerts.groups.containsKey(k)) k]),
      if (rest.isNotEmpty) (Icons.notifications_rounded, 'هی تر', rest),
    ];
  }

  Widget _panel((IconData, String, List<String>) g) {
    final (icon_, title, kinds) = g;
    final on = kinds.where((k) => !off.contains(k)).length;
    return ProPanel(
      title: title,
      icon: icon_,
      trailing: Text('$on لە ${kinds.length}', style: const TextStyle(fontWeight: FontWeight.w800)),
      children: [
        for (final k in kinds)
          ProSwitchTile(
            switchKey: Key('notify-admin-$k'),
            icon: icon(k),
            title: AdminAlerts.groups[k]!.$1,
            subtitle: AdminAlerts.groups[k]!.$2,
            value: !off.contains(k),
            onChanged: (v) => onChanged([k], v),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final panels = [for (final g in _all) _panel(g)];
        Widget column(List<Widget> l) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, w) in l.indexed) ...[if (i > 0) const SizedBox(height: 12), w],
            ]);
        if (c.maxWidth < 720) return column(panels);
        // شاشەی پان: گرووپی یەکەم (درێژترین) لە لایەک، ئەوانی تر لە لای تر
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: column(panels.take(1).toList())),
          const SizedBox(width: 12),
          Expanded(child: column(panels.skip(1).toList())),
        ]);
      });
}
