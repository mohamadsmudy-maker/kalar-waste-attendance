// lib/screens/admin/exchange_rate_card.dart
//
// 💵 نرخی دۆلار بۆ هەر مانگێک: مووچەی دۆلاری (بۆ نموونە کرێکارانی بیانی) بەم نرخە
// دەکرێتە دینار لە ڕاپۆرت و لیستی مووچەدا. ئەگەر مانگێک دانەنرابێت، دوایین نرخ بەکاردێت.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../services/attendance_service.dart';
import '../attendance_widgets.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/pro_ui.dart';

class ExchangeRateCard extends StatefulWidget {
  const ExchangeRateCard({super.key, this.loader});

  /// بۆ تاقیکردنەوە
  final Future<List<(DateTime, num)>> Function()? loader;

  @override
  State<ExchangeRateCard> createState() => _ExchangeRateCardState();
}

class _ExchangeRateCardState extends State<ExchangeRateCard> {
  List<(DateTime, num)>? _rates;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final r = await (widget.loader ?? AttendanceService.exchangeRates)();
      if (mounted) setState(() => _rates = r);
    } catch (e) {
      debugPrint('⚠️ rates: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  static String _ym(DateTime m) => '${m.month}/${m.year}';

  num? _rateFor(DateTime month) {
    for (final (m, r) in _rates ?? const <(DateTime, num)>[]) {
      if (!DateTime(m.year, m.month).isAfter(month)) return r;
    }
    return null;
  }

  Future<void> _edit(DateTime month) async {
    final c = TextEditingController(text: _rateFor(month)?.round().toString() ?? '');
    final v = await showDialog<num>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: Text('نرخی دۆلار — مانگی ${_ym(month)}'),
          content: TextField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: '1 دۆلار = چەند دینار؟', hintText: '1500', border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton(onPressed: () => Navigator.pop(ctx, num.tryParse(c.text.trim())), child: const Text('پاشەکەوت')),
          ],
        ),
      ),
    );
    c.dispose();
    if (v == null) return;
    if (v < 100 || v > 100000) {
      if (mounted) attSnack(context, 'نرخەکە ڕاست نییە', ok: false);
      return;
    }
    try {
      await AttendanceService.setExchangeRate(month, v);
      if (mounted) attSnack(context, 'نرخی دۆلار بۆ ${_ym(month)} دانرا ✅');
      await _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    }
  }

  Future<void> _otherMonth(DateTime thisMonth) async {
    final d = await showDatePicker(
      context: context,
      initialDate: thisMonth,
      firstDate: DateTime(thisMonth.year - 2),
      lastDate: DateTime(thisMonth.year + 1, 12, 31),
    );
    if (d != null) await _edit(DateTime(d.year, d.month));
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final thisMonth = DateTime(now.year, now.month);
    final rates = _rates;
    if (_error) return attErrorView('نەتوانرا بار بکرێت', _load);
    if (rates == null) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
    final current = _rateFor(thisMonth);
    final setThisMonth = rates.any((r) => r.$1.year == now.year && r.$1.month == now.month);
    final before = [for (final r in rates) if (!(r.$1.year == now.year && r.$1.month == now.month)) r];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const ProHint('مووچەی دۆلاری (بۆ نموونە کرێکارانی بیانی) بەم نرخە دەکرێتە دینار لە لیستی مووچەدا.'),
      const SizedBox(height: 14),
      // نرخی ئەم مانگە
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(gradient: AppColors.emblemGradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
        child: Wrap(spacing: 20, runSpacing: 14, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('مانگی ${_ym(thisMonth)}', style: const TextStyle(color: AppColors.goldSoft, fontWeight: FontWeight.w700)),
            if (current == null)
              const Text('نرخ دانەنراوە', style: TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w800))
            else
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: AttendanceService.money(current),
                    style: TextStyle(
                        fontFamily: AppTheme.display, color: Colors.white, fontSize: 34, height: 1.3, fontWeight: FontWeight.w800)),
                const TextSpan(text: '  دینار بۆ 1\$', style: TextStyle(color: Colors.white70)),
              ])),
            if (current != null && !setThisMonth)
              const Text('نرخی مانگی پێشووە — بۆ ئەم مانگە دایبنێ',
                  style: TextStyle(color: AppColors.gold, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
          ]),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: AppColors.brandDeep),
            onPressed: () => _edit(thisMonth),
            icon: Icon(setThisMonth ? Icons.edit_rounded : Icons.add_rounded, size: 20),
            label: Text(setThisMonth ? 'گۆڕینی نرخ' : 'دانانی نرخ'),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      ProPanel(
        title: 'مانگەکانی پێشوو',
        icon: Icons.history_rounded,
        trailing: TextButton.icon(
          icon: const Icon(Icons.calendar_month_rounded, size: 20),
          label: const Text('مانگێکی تر'),
          onPressed: () => _otherMonth(thisMonth),
        ),
        children: [
          if (before.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('هێشتا نرخی هیچ مانگێکی تر دانەنراوە', style: TextStyle(color: AppColors.muted)),
            )
          else
            for (final (m, r) in before.take(12))
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                title: Text('مانگی ${_ym(m)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  ProTag('${AttendanceService.money(r)} دینار', color: AppColors.warn),
                  IconButton(tooltip: 'دەستکاری', icon: Icon(Icons.edit_rounded, size: 20, color: AppColors.brand), onPressed: () => _edit(m)),
                ]),
              ),
        ],
      ),
    ]);
  }
}
