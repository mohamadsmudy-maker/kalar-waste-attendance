// lib/screens/admin/holidays_card.dart
//
// 📅 سەرپەرشتیار: پشووە فەرمییەکان. هەینی خۆکارانە پشووە.
//   لە ڕۆژی پشوودا نەهاتن ئامادەنەبوون نییە؛ هاتن = ڕۆژێکی ئیزافی (مووچەی ڕۆژێک).
//   ئامادەنەبوونی شەممە ← هەینی پێشووتریش ئامادەنەبوون هەژمار دەکرێت (جگە لە تیمی ناوبازاڕ).
import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../services/attendance_service.dart';
import '../../services/features.dart';
import '../attendance_widgets.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/pro_ui.dart';

class HolidaysCard extends StatefulWidget {
  const HolidaysCard({super.key, this.loader});

  /// بۆ تاقیکردنەوە
  final Future<List<Holiday>> Function(int year)? loader;

  @override
  State<HolidaysCard> createState() => _HolidaysCardState();
}

class _HolidaysCardState extends State<HolidaysCard> {
  int _year = DateTime.now().year;
  List<Holiday>? _items;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// ژمارەی دوایین بارکردن: وەڵامی ساڵێکی کۆن کە درەنگ دێت پشتگوێ دەخرێت
  int _req = 0;

  Future<void> _load() async {
    final req = ++_req;
    setState(() => _error = false);
    try {
      final items = await (widget.loader ?? (y) => AttendanceService.holidays(year: y))(_year);
      if (mounted && req == _req) setState(() => _items = items);
    } catch (e) {
      debugPrint('⚠️ holidays: $e');
      if (mounted && req == _req) setState(() => _error = true);
    }
  }

  Future<void> _add() async {
    var day = DateTime.now();
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, set) => AttAlert(
            title: const Text('پشووی فەرمی'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_month_rounded),
                label: Text('بەروار: ${AttendanceService.dmy(day)}'),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: day,
                    firstDate: DateTime(DateTime.now().year - 1),
                    lastDate: DateTime(DateTime.now().year + 2),
                  );
                  if (d != null) set(() => day = d);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: name,
                maxLength: 80,
                decoration: const InputDecoration(
                    labelText: 'ناوی پشوو', hintText: 'بۆ نموونە: نەورۆز', border: OutlineInputBorder()),
              ),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('زیادکردن')),
            ],
          ),
        ),
      ),
    );
    final n = name.text.trim();
    name.dispose();
    if (ok != true) return;
    if (n.length < 2) {
      if (mounted) attSnack(context, 'ناوی پشووەکە بنووسە', ok: false);
      return;
    }
    try {
      await AttendanceService.saveHoliday(day, n);
      if (day.year != _year) _year = day.year;
      await _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    }
  }

  Future<void> _delete(Holiday h) async {
    if (!await attConfirm(context, title: 'سڕینەوەی پشووی ${AttendanceService.dmy(h.day)}؟')) return;
    try {
      await AttendanceService.deleteHoliday(h.day);
      await _load();
    } catch (e) {
      if (mounted) attSnack(context, 'نەسڕایەوە', ok: false);
    }
  }

  void _shiftYear(int d) {
    setState(() => _year += d);
    _load();
  }

  Widget _row(Holiday h) {
    final now = DateTime.now();
    final left = h.day.difference(DateTime(now.year, now.month, now.day)).inDays;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      leading: Container(
        width: 52,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: left < 0 ? AppColors.wash : AppColors.mint,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Text('${h.day.day}/${h.day.month}',
            textDirection: TextDirection.ltr,
            style: TextStyle(fontWeight: FontWeight.w900, color: left < 0 ? AppColors.muted : AppColors.deepText)),
      ),
      title: Text(h.name, style: TextStyle(fontWeight: FontWeight.w800, color: left < 0 ? AppColors.muted : null)),
      subtitle: Text(
        [
          kuDayNames[h.day.weekday - 1],
          switch (left) { 0 => 'ئەمڕۆ', 1 => 'سبەی', < 0 => 'تێپەڕیوە', _ => '$left ڕۆژی تر' },
        ].join(' • '),
        style: const TextStyle(fontSize: AppText.sm),
      ),
      trailing: IconButton(
        tooltip: 'سڕینەوە',
        icon: Icon(Icons.delete_outline_rounded, color: AppColors.muted),
        onPressed: () => _delete(h),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ProHint(
        'هەینی خۆکارانە پشووە و پارەی پێدەدرێت؛ نەهاتن تیایدا ئامادەنەبوون نییە. '
        'تیمێک کە هەینیش کار دەکات لە «تیم و شەفتەکان» دیاری دەکرێت: هەر کەسێک ئامادە بێت یەک ئیزافی وەردەگرێت. '
        'ئەوەی ڕۆژی شەممە بێت، هەینی پێشووتریشی بە هاتوو دەژمێردرێت'
        '${FeatureService.current.value.saturdayTakesFriday ? '؛ ئەوەی نەیەت، بە ئامادەنەبوون، جگە لەو تیمانەی هەینی کار دەکەن '
            '(وەک ناوبازاڕ) و چاودێرەکانیان. دەتوانیت لە «ژماردنی مووچە» ئەمە بکوژێنیتەوە.' : '. نەهاتنی شەممە دەست لە هەینی نادات.'}',
      ),
      const SizedBox(height: 14),
      ProPanel(
        title: 'پشووە فەرمییەکان',
        icon: Icons.event_available_rounded,
        color: attGreen,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'ساڵی پێشوو', onPressed: () => _shiftYear(-1), icon: const Icon(Icons.chevron_left_rounded)),
          Text('$_year', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
          IconButton(tooltip: 'ساڵی دواتر', onPressed: () => _shiftYear(1), icon: const Icon(Icons.chevron_right_rounded)),
        ]),
        children: [
          if (_error)
            attErrorView('نەتوانرا بار بکرێت', _load)
          else if (items == null)
            const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator())
          else if (items.isEmpty)
            attEmptyView(Icons.event_available_rounded, 'هیچ پشوویەک بۆ ئەم ساڵە دانەنراوە')
          else
            for (final h in items) _row(h),
        ],
      ),
      const SizedBox(height: 14),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add_rounded), label: const Text('پشووی نوێ')),
      ),
    ]);
  }
}
