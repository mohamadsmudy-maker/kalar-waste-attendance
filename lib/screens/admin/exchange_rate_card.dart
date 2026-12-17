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
            decoration: const InputDecoration(labelText: '١ دۆلار = چەند دینار؟', hintText: '1500', border: OutlineInputBorder()),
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

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final thisMonth = DateTime(now.year, now.month);
    final rates = _rates;
    final current = rates == null ? null : _rateFor(thisMonth);
    final setThisMonth = rates?.any((r) => r.$1.year == now.year && r.$1.month == now.month) ?? false;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.currency_exchange_rounded, color: attGreen),
            SizedBox(width: 8),
            Expanded(child: Text('نرخی دۆلار', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg))),
          ]),
          Text('مووچەی دۆلاری (بۆ نموونە کرێکارانی بیانی) بەم نرخە دەکرێتە دینار لە لیستی مووچەدا.',
              style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          const SizedBox(height: 8),
          if (_error)
            attErrorView('نەتوانرا بار بکرێت', _load)
          else if (rates == null)
            const LinearProgressIndicator()
          else ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (setThisMonth ? attGreen : attOrange).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(children: [
                Expanded(
                  child: Text(
                    current == null
                        ? 'مانگی ${_ym(thisMonth)}: نرخ دانەنراوە'
                        : 'مانگی ${_ym(thisMonth)}: ١\$ = ${AttendanceService.money(current)} دینار'
                              '${setThisMonth ? '' : '\n(نرخی مانگی پێشووە — بۆ ئەم مانگە دایبنێ)'}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                FilledButton(onPressed: () => _edit(thisMonth), child: const Text('دانان')),
              ]),
            ),
            for (final (m, r) in rates.take(6))
              if (!(m.year == now.year && m.month == now.month))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${_ym(m)}:  ١\$ = ${AttendanceService.money(r)} دینار'),
                  trailing: IconButton(tooltip: 'دەستکاری', icon: const Icon(Icons.edit_rounded), onPressed: () => _edit(m)),
                ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.calendar_month_rounded),
                label: const Text('مانگێکی تر'),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: thisMonth,
                    firstDate: DateTime(now.year - 2),
                    lastDate: DateTime(now.year + 1, 12, 31),
                  );
                  if (d != null) await _edit(DateTime(d.year, d.month));
                },
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
