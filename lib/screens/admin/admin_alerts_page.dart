// lib/screens/admin/admin_alerts_page.dart
//
// 🔔 ئاگادارییەکانی ئەدمین: لە سەرەتا تەنها یەک دوگمە (ژمارە + کورتە)، بە دەستلێدان
// پەیجێکی تەواو دەکرێتەوە، بە گرووپ (سەر کار، داواکاری، ئامادەبوون، ئۆتۆمبێل و مەخزەن).
// هەر دێڕێک بەشەکەی خۆی دەکاتەوە.
import 'package:flutter/material.dart';

import '../../services/admin_tools.dart';
import '../../theme.dart';
import '../../widgets/app_window.dart';

/// (کلیل، ناوی کورت، ڕوونکردنەوە، ئایکۆن، ڕەنگ)
typedef AlertKind = (String, String, String, IconData, Color);

/// گرووپەکان بە ڕیز؛ هەر کلیلێک لە [AdminAlerts.labels]
const List<(String, List<AlertKind>)> adminAlertGroups = [
  (
    'لە سەر کار',
    [
      ('mocked', 'GPSی ساختە', 'ئەمڕۆ شوێنی ساختەیان ناردووە', Icons.gpp_maybe_rounded, Color(0xFFB3261E)),
      ('gps_off', 'لۆکەیشن کوژاوە', 'لە کاتی کاردا لۆکەیشنیان کوژاندەوە', Icons.location_off_rounded, Color(0xFFB3261E)),
      ('outside', 'دەرەوەی ناوچە', 'ئێستا لە دەرەوەی ناوچەی کارەکەیانن', Icons.wrong_location_rounded, Color(0xFFC25E00)),
      ('silent', 'بێ شوێن', 'ماوەیەکی زۆرە لە کاتی کاردا شوێنیان نەهاتووە', Icons.signal_wifi_off_rounded, Color(0xFFC25E00)),
      ('missed_checks', 'پشکنینی وەڵامنەدراو', 'وەڵامی پشکنینی لەناکاویان نەداوەتەوە', Icons.notifications_off_rounded, Color(0xFFC25E00)),
      ('together', 'دوو مۆبایل پێکەوە', 'دوو مۆبایل هەمیشە پێکەوەن (پشکنینی هاوکات)', Icons.phonelink_ring_rounded, Color(0xFFC25E00)),
    ],
  ),
  (
    'داواکاری و پەسەندکردن',
    [
      ('holds', 'شەفتی ڕاگیراو', 'کەم کەس دەستیان پێ کردبوو: کێ هاتبوو؟', Icons.wifi_off_rounded, Color(0xFFB3261E)),
      ('review', 'هاتن بۆ سەیرکردن', 'دوور، کورت، بێ شوێن یان سێلفی؛ بڕیار لای تۆیە', Icons.rule_rounded, Color(0xFF2B57A8)),
      ('requests', 'داواکاریی چاودێران', 'زیادکردن، لابردن و چاککردنی ئامادەبوون', Icons.inbox_rounded, Color(0xFF2B57A8)),
      ('leaves', 'داوای مۆڵەت', 'چاوەڕێی پەسەندکردنن', Icons.event_busy_rounded, Color(0xFF2B57A8)),
      ('overtime', 'ئیزافی', 'ئیزافیی چاودێر بۆ پەسەندکردن', Icons.more_time_rounded, Color(0xFF2B57A8)),
      ('accounts', 'ئەکاونتی نوێ', 'کەسێک ئەکاونتی دروست کردووە', Icons.person_add_alt_1_rounded, Color(0xFF2B57A8)),
      ('devices', 'مۆبایلی نوێ', 'کرێکار مۆبایلەکەی گۆڕیوە', Icons.phone_android_rounded, Color(0xFF2B57A8)),
      ('faces', 'وێنەی سەرەکی', 'وێنەی نوێ بۆ پەسەندکردن', Icons.face_retouching_natural_rounded, Color(0xFF2B57A8)),
      ('complaints', 'سکاڵای کراوە', 'سکاڵای هاووڵاتیان', Icons.report_rounded, Color(0xFF2B57A8)),
      ('staff_complaints', 'سکاڵای کارمەندان', 'نووسین، وێنە یان دەنگ لە کارمەندانەوە', Icons.record_voice_over_rounded, Color(0xFF2B57A8)),
      ('swaps', 'گۆڕینی ئۆتۆمبێل', 'چاوەڕێی پەسەندکردنە', Icons.swap_horiz_rounded, Color(0xFF2B57A8)),
    ],
  ),
  (
    'ئۆتۆمبێل و مەخزەن',
    [
      ('repairs', 'چاککردنەوەی ئۆتۆمبێل', 'ئۆتۆمبێل پێویستی بە چاککردنەوەیە', Icons.car_repair_rounded, Color(0xFF2F4A5C)),
      ('lots', 'کەرەستەی کۆن', 'لای چاودێرانە و نەگەڕاوەتەوە', Icons.inventory_2_rounded, Color(0xFF2F4A5C)),
      ('expiring', 'بەڵگەنامە', 'بەسەرچووە یان نزیکە لە بەسەرچوون', Icons.badge_rounded, Color(0xFF2F4A5C)),
    ],
  ),
];

/// ناوی کورتی هەر کلیلێک (بۆ کورتەی دوگمەکە)
String _short(String key) {
  for (final (_, kinds) in adminAlertGroups) {
    for (final k in kinds) {
      if (k.$1 == key) return k.$2;
    }
  }
  return AdminAlerts.labels[key] ?? key;
}

/// ڕیزی کورتە: گرنگترین سەرەتا (سەر کار ← ئامادەبوون ← ئەوانی تر)
List<(String, int)> _summaryParts(AdminAlerts a) => [
      for (final k in adminAlertGroups.first.$2)
        if ((a.counts[k.$1] ?? 0) > 0) (_short(k.$1), a.counts[k.$1]!),
      if (a.notSubmitted.isNotEmpty) ('لیستی نەنێردراو', a.notSubmitted.length),
      for (final (_, kinds) in adminAlertGroups.skip(1))
        for (final k in kinds)
          if ((a.counts[k.$1] ?? 0) > 0) (_short(k.$1), a.counts[k.$1]!),
    ];

/// بەشێکی ئاگادارییەکان بۆ شاشەی سەرەتا: یەک دێڕ، کە بە کلیک پەیجەکەی دەکرێتەوە
typedef AlertBoard = ({String title, IconData icon, Color color, int n, String about, List<String> keys});

/// هەمیشە هەمان چوار دێڕ بە هەمان ڕیز، بۆ ئەوەی چاو فێری شوێنەکانیان ببێت
List<AlertBoard> adminAlertBoard(AdminAlerts a) {
  AlertBoard of(String title, IconData icon, Color color, List<AlertKind> kinds) {
    final on = [for (final k in kinds) if ((a.counts[k.$1] ?? 0) > 0) k];
    return (
      title: title,
      icon: icon,
      color: color,
      n: on.fold(0, (s, k) => s + a.counts[k.$1]!),
      about: [for (final k in on) '${k.$2} ${a.counts[k.$1]}'].join(' • '),
      keys: [for (final k in on) k.$1],
    );
  }

  final [(_, field), (_, asks), (_, cars)] = adminAlertGroups;
  return [
    of('کرێکارانی سەر کار', Icons.engineering_rounded, AppColors.absent, field),
    (
      title: 'لیستی ئامادەبوون',
      icon: Icons.fact_check_rounded,
      color: AppColors.hiVisText,
      n: a.notSubmitted.length,
      about: a.notSubmitted.isEmpty ? '' : 'نەنێردراوە: ${a.notSubmitted.join('، ')}',
      keys: [if (a.notSubmitted.isNotEmpty) 'not_submitted'],
    ),
    of('داواکاری و پەسەندکردن', Icons.inbox_rounded, const Color(0xFF2B57A8), asks),
    of('ئۆتۆمبێل و مەخزەن', Icons.local_shipping_rounded, const Color(0xFF2F4A5C), cars),
  ];
}

/// دوگمەی ئاگادارییەکان لە ماڵەوە
class AdminAlertsTile extends StatelessWidget {
  const AdminAlertsTile({super.key, required this.alerts, required this.onOpen});

  final AdminAlerts alerts;

  /// بەشی کلیلێک بکەرەوە
  final void Function(String key) onOpen;

  @override
  Widget build(BuildContext context) {
    final total = alerts.total;
    if (total == 0) return const SizedBox.shrink();
    final field = adminAlertGroups.first.$2.any((k) => (alerts.counts[k.$1] ?? 0) > 0);
    final c = field ? AppColors.absent : AppColors.hiVisText;
    final parts = _summaryParts(alerts);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        side: BorderSide(color: c.withValues(alpha: .4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('admin-alerts'),
        onTap: () => showAdminAlerts(context, alerts, onOpen),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: c.withValues(alpha: .13), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Icon(Icons.notifications_active_rounded, size: 24, color: AppColors.fg(c)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('ئاگادارییەکان', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                const SizedBox(height: 2),
                Text(
                  [for (final (t, n) in parts) '$t $n'].join(' • '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, height: 1.4),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Container(
              constraints: const BoxConstraints(minWidth: 32),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              alignment: Alignment.center,
              decoration: ShapeDecoration(color: AppColors.fill(c), shape: const StadiumBorder()),
              child: Text('$total',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: Colors.white)),
            ),
            const SizedBox(width: 2),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ]),
        ),
      ),
    );
  }
}

/// پەیجی ئاگادارییەکان
/// [only]: تەنها ئەم کلیلانە (یەک بەش)
Future<void> showAdminAlerts(BuildContext context, AdminAlerts all, void Function(String key) onOpen, {List<String>? only}) =>
    showAppPage<void>(context, (ctx) {
      final a = only == null
          ? all
          : AdminAlerts(
              {for (final e in all.counts.entries) if (only.contains(e.key)) e.key: e.value},
              only.contains('not_submitted') ? all.notSubmitted : const [],
            );
      void open(String key) {
        Navigator.of(ctx).pop();
        onOpen(key);
      }

      Widget head(String t) => Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(t, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: AppColors.muted)),
          );

      final groups = [
        for (final (title, kinds) in adminAlertGroups)
          (title, [for (final k in kinds) if ((a.counts[k.$1] ?? 0) > 0) k]),
      ];
      return AppWindow(
        title: 'ئاگادارییەکان',
        subtitle: '${a.total} ئاگاداری • بۆ بینین دەستی لێ بدە',
        icon: Icons.notifications_active_rounded,
        accent: AppColors.hiVisText,
        children: [
          // گرنگترین سەرەتا: ئەوانەی ئێستا لە سەر کارن
          if (groups.first.$2.isNotEmpty) ...[
            head(groups.first.$1),
            for (final k in groups.first.$2) _AlertRow(kind: k, n: a.counts[k.$1]!, onTap: () => open(k.$1)),
          ],
          if (a.notSubmitted.isNotEmpty) ...[
            head('ئامادەبوون'),
            _AlertRow(
              kind: (
                'not_submitted',
                'لیستی نەنێردراو',
                'ئەم تیمانە هێشتا لیستی ئامادەبوونیان نەناردووە',
                Icons.assignment_late_rounded,
                AppColors.hiVisText,
              ),
              n: a.notSubmitted.length,
              teams: a.notSubmitted,
              onTap: () => open('not_submitted'),
            ),
          ],
          for (final (title, kinds) in groups.skip(1))
            if (kinds.isNotEmpty) ...[
              head(title),
              for (final k in kinds) _AlertRow(kind: k, n: a.counts[k.$1]!, onTap: () => open(k.$1)),
            ],
        ],
      );
    });

class _AlertRow extends StatelessWidget {
  const _AlertRow({required this.kind, required this.n, required this.onTap, this.teams = const []});

  final AlertKind kind;
  final int n;
  final VoidCallback onTap;
  final List<String> teams;

  @override
  Widget build(BuildContext context) {
    final (key, title, about, icon, color) = kind;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('alert-$key'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Icon(icon, size: 22, color: AppColors.fg(color)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
                    Text(about, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, height: 1.4)),
                  ]),
                ),
                const SizedBox(width: 8),
                Text('$n', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.h2, color: AppColors.fg(color))),
                Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ]),
              if (teams.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final t in teams)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: .09),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Text(t, style: TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.sm, color: AppColors.fg(color))),
                    ),
                ]),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
