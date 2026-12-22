// lib/screens/pay_history_card.dart
//
// 💰 مێژووی مووچە لە پرۆفایلی کرێکار (سەرپەرشتیار): هەر مانگێک ڕیزێک، دەستلێدان وردەکاری.
import 'package:flutter/material.dart';

import '../services/attendance_service.dart';
import '../services/pay_history.dart';
import '../theme.dart';
import 'attendance_widgets.dart';

class PayHistoryCard extends StatefulWidget {
  const PayHistoryCard({super.key, required this.workerId, this.shifts = const [], this.loader});

  final int workerId;
  final List<AttShift> shifts;

  /// بۆ تاقیکردنەوە
  final Future<List<PayMonth>> Function()? loader;

  @override
  State<PayHistoryCard> createState() => _PayHistoryCardState();
}

class _PayHistoryCardState extends State<PayHistoryCard> {
  static const _months = [
    'کانوونی ٢', 'شوبات', 'ئازار', 'نیسان', 'ئایار', 'حوزەیران',
    'تەممووز', 'ئاب', 'ئەیلوول', 'تشرینی ١', 'تشرینی ٢', 'کانوونی ١',
  ];

  List<PayMonth>? _rows;
  bool _error = false;
  int? _open;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final r = await (widget.loader ?? () => PayHistory.load(widget.workerId))();
      if (mounted) setState(() => _rows = r);
    } catch (e) {
      debugPrint('⚠️ pay history: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  String _shift(String k) =>
      widget.shifts.where((s) => s.key == k).firstOrNull?.name ??
      switch (k) {
        'morning' => 'بەیانیان',
        'evening' => 'ئێواران',
        _ => k,
      };

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final max = rows == null || rows.isEmpty ? 1 : rows.fold<num>(1, (a, m) => m.net > a ? m.net : a);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: const [BoxShadow(color: Color(0x0F0B3D24), blurRadius: 16, offset: Offset(0, 4))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: attGreen.withValues(alpha: .10), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: const Icon(Icons.history_edu_rounded, color: attGreen, size: 20),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('مووچەی مانگەکان', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            ),
          ]),
          const SizedBox(height: 10),
          if (_error)
            TextButton.icon(
                onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: const Text('بار نەکرا، دووبارە'))
          else if (rows == null)
            const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
          else if (rows.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('هێشتا هیچ مووچەیەکی تۆمار نەکراوە', style: TextStyle(color: AppColors.muted)),
            )
          else
            for (final (i, m) in rows.indexed) ...[
              if (i > 0) const Divider(height: 1),
              InkWell(
                onTap: () => setState(() => _open = _open == i ? null : i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(
                        child: Text('${_months[m.month.month - 1]} ${m.month.year}',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
                      ),
                      if (!m.closed)
                        Padding(
                          padding: EdgeInsetsDirectional.only(end: 6),
                          child: Text('تا ئێستا', style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
                        ),
                      Text('${AttendanceService.money(m.net)} د.',
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                      Icon(_open == i ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                          color: AppColors.muted, size: 20),
                    ]),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: (m.net / max).toDouble().clamp(0, 1),
                        minHeight: 6,
                        backgroundColor: AppColors.line,
                        valueColor: AlwaysStoppedAnimation(m.closed ? AppColors.brand : const Color(0xFF9CC9AE)),
                      ),
                    ),
                    if (_open == i)
                      for (final (shift, net, days, notes) in m.shifts)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${_shift(shift)}: ${AttendanceService.money(net)} د. • $days ڕۆژ کار',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.sm)),
                            if (notes.isNotEmpty)
                              Text(notes, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                          ]),
                        ),
                  ]),
                ),
              ),
            ],
        ]),
      ),
    );
  }
}
