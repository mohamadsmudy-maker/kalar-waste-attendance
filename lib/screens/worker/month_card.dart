// lib/screens/worker/month_card.dart
//
// 💰 مانگی کارمەند لە یەک کارتدا: پارە تا ئەمڕۆ، هێڵی ڕۆژەکان و سێ ژمارە ([MonthCard]).
// لە پەڕەی سەرەکی کورتەکەیەتی ([HomeMonthCard]): بە دەستلێدان هەمووی دەکرێتەوە.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/features.dart';
import '../../services/my_month.dart';
import '../../services/server_clock.dart';
import '../../theme.dart';
import '../../widgets/home_kit.dart';
import '../../widgets/refresh_bus.dart';

/// سەوزی تۆخی کارتەکانی کارمەند
const workerDeep = [Color(0xFF06221A), AppColors.brandDeep, Color(0xFF1A6046)];

/// ژمارەکانی مانگ: هەمان ژمارە لە کورتە و لە کارتە گەورەکە. (ناو، ژمارە، ڕەنگی سەر سەوز)
List<(String, num, Color)> monthCounts(MyMonth data, {bool office = false}) => [
      office
          ? (
              'ڕۆژی بە پارە',
              data.days.values.where(const {MonthDay.paid, MonthDay.friday, MonthDay.leave}.contains).length,
              const Color(0xFF6FD3A0)
            )
          : ('ڕۆژی ئامادە', data.sum((r) => r.daysPresent), const Color(0xFF6FD3A0)),
      ('ئامادەنەبوون', data.absentCount, const Color(0xFFF08A7E)),
      if (data.missingCount > 0) ('تۆمار نەکراو', data.missingCount, const Color(0xFFF2B35E)),
      ('مۆڵەت', data.sum((r) => r.daysLeave), const Color(0xFF8DB4F2)),
    ];

class MonthCard extends StatelessWidget {
  const MonthCard({super.key, required this.data, required this.money, this.office = false});

  final MyMonth data;

  /// سەرپەرشتیار ڕێگەی داوە مووچە ببینرێت؟
  final bool money;

  /// ستافی ئیدارە: لیستی ئامادەبوونی نییە، بۆیە ڕۆژە بە پارەکان دەژمێردرێن نەک «ئامادە 0»
  final bool office;

  @override
  Widget build(BuildContext context) {
    final days = data.days;
    int count(Set<MonthDay> s) => days.values.where(s.contains).length;
    final strip = [
      (count({MonthDay.paid, MonthDay.friday}), const Color(0xFF6FD3A0)),
      (count({MonthDay.leave}), const Color(0xFF8DB4F2)),
      (count({MonthDay.missing}), const Color(0xFFF2B35E)),
      (count({MonthDay.absent}), const Color(0xFFF08A7E)),
      (count({MonthDay.today, MonthDay.future}), const Color(0x26FFFFFF)),
    ];
    final current = data.isCurrent;
    final span = data.span;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: const LinearGradient(
            begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd, colors: workerDeep),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (money) ...[
          Text(current ? 'مووچەکەت تا ئەمڕۆ' : 'کۆی پارەی ئەم مانگە',
              textAlign: TextAlign.center, style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.md)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('${AttendanceService.money(data.total)} دینار',
                key: const Key('account-earned'),
                style: const TextStyle(
                    fontSize: 34, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -.5)),
          ),
          if (current)
            Text(
              span == 0
                  ? 'یەکەم ڕۆژی مانگە، ئەمڕۆ دوای تەواوبوون دەژمێردرێت'
                  : 'بۆ $span ڕۆژی تێپەڕیوی ئەم مانگە (ئەمڕۆ ناژمێردرێت)',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm),
            ),
          const SizedBox(height: 14),
        ],
        // هێڵی مانگ: هەر بەشێک ژمارەی ڕۆژەکانی ئەو دۆخەیە
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 10,
            child: Row(children: [
              for (final (n, c) in strip)
                if (n > 0)
                  Expanded(flex: n, child: Container(color: c, margin: const EdgeInsetsDirectional.only(end: 2))),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          for (final (i, (label, value, dot)) in monthCounts(data, office: office).indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _count(label, value, dot)),
          ],
        ]),
      ]),
    );
  }

  Widget _count(String label, num value, Color dot) => Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        decoration: BoxDecoration(
          color: const Color(0x1AFFFFFF),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: const Color(0x26FFFFFF)),
        ),
        child: Column(children: [
          Text('$value', style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text(label, style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm)),
            ]),
          ),
        ]),
      );
}

/// کورتەی مانگ لە پەڕەی سەرەکی: خۆی بار دەبێت، بێ ئینتەرنێتیش لە کۆپیی هەڵگیراوەوە.
/// ئەگەر هیچی دەست نەکەوت، پەڕەکە بەبێ ئەو کارتە دەمێنێتەوە (هەڵە لەسەر پەڕەی سەرەکی پیشان نادرێت).
class HomeMonthCard extends StatefulWidget {
  const HomeMonthCard({super.key, required this.workerId, this.onTap, this.office = false, this.brief = false});

  final int? workerId;
  final VoidCallback? onTap;
  final bool office;

  /// تەنها پارەکە (پەڕەکە کارتی گرنگتری هەیە). ئەگەر پارە شاردراوەتەوە، ژمارەی ڕۆژەکان هەر دەمێننەوە.
  final bool brief;

  @override
  State<HomeMonthCard> createState() => _HomeMonthCardState();
}

class _HomeMonthCardState extends State<HomeMonthCard> with RefreshOn {
  MyMonth? _data;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _data = MyMonth.latestOf(widget.workerId, ServerClock.now());
    _load();
  }

  @override
  void onRefreshAll() => _load();

  Future<void> _load() async {
    if (widget.workerId == null) return;
    final now = ServerClock.now();
    try {
      final m = await MyMonth.load(DateTime(now.year, now.month), workerId: widget.workerId);
      if (mounted) {
        setState(() {
          _data = m;
          _failed = false;
        });
      }
    } catch (e) {
      debugPrint('⚠️ month card: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _data;
    if (widget.workerId == null || (m == null && _failed)) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: FeatureService.current,
      builder: (_, f, _) {
        final money = f.workerSeesMoney;
        return HomeCard(
          key: const Key('home-month'),
          onTap: widget.onTap,
          children: [
            HomeHead(Icons.account_balance_wallet_rounded, money ? 'مووچە و مانگەکەم' : 'مانگەکەم', more: 'وردەکاری'),
            // جێگەکەی دەگیرێت، بۆ ئەوەی پەڕەکە دوای بارکردن نەجوڵێت
            if (m == null)
              SizedBox(
                key: const Key('month-loading'),
                height: widget.brief && money ? 40 : 110,
                child: const Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (money)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${AttendanceService.money(m.total)} دینار',
                          key: const Key('account-earned'),
                          style: TextStyle(
                              fontSize: 26, fontWeight: FontWeight.w900, height: 1.3, color: AppColors.deepText)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('تا ئەمڕۆ',
                          style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, color: AppColors.muted)),
                    ),
                  ]),
                ),
              if (!widget.brief || !money)
                HomeCounts([
                  for (final (label, n, _) in monthCounts(m, office: widget.office))
                    (
                      '$n',
                      label,
                      switch (label) {
                        'ئامادەنەبوون' => AppColors.absent,
                        'تۆمار نەکراو' => AppColors.warn,
                        'مۆڵەت' => AppColors.leave,
                        _ => AppColors.present,
                      }
                    ),
                ]),
            ],
          ],
        );
      },
    );
  }
}
