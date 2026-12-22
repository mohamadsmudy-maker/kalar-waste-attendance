// lib/screens/admin/holidays_card.dart
//
// 📅 سەرپەرشتیار: پشووە فەرمییەکان. هەینی خۆکارانە پشووە.
//   لە ڕۆژی پشوودا نەهاتن ئامادەنەبوون نییە؛ هاتن = ڕۆژێکی ئیزافی (مووچەی ڕۆژێک).
//   ئامادەنەبوونی شەممە ← هەینی پێشووتریش ئامادەنەبوون هەژمار دەکرێت.
import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../services/attendance_service.dart';
import '../attendance_widgets.dart';
import '../../widgets/att_alert.dart';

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

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final items = await (widget.loader ?? (y) => AttendanceService.holidays(year: y))(_year);
      if (mounted) setState(() => _items = items);
    } catch (e) {
      debugPrint('⚠️ holidays: $e');
      if (mounted) setState(() => _error = true);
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

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.event_available_rounded, color: attBlue),
            const SizedBox(width: 8),
            const Expanded(child: Text('پشووە فەرمییەکان', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg))),
            IconButton(tooltip: 'پێشوو', 
                onPressed: () {
                  setState(() => _year--);
                  _load();
                },
                icon: const Icon(Icons.chevron_left_rounded)),
            Text('$_year', style: const TextStyle(fontWeight: FontWeight.w800)),
            IconButton(tooltip: 'دواتر', 
                onPressed: () {
                  setState(() => _year++);
                  _load();
                },
                icon: const Icon(Icons.chevron_right_rounded)),
          ]),
          Text(
            'هەینی خۆکارانە پشووە. لە ڕۆژی پشوودا نەهاتن ئامادەنەبوون نییە، و هاتن = ڕۆژێکی ئیزافی. '
            'ئەوەی ڕۆژی شەممە ئامادەنەبوون بێت، هەینی پێشووتریشی بە ئامادەنەبوون هەژمار دەکرێت.',
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
          ),
          const SizedBox(height: 6),
          if (_error)
            attErrorView('نەتوانرا بار بکرێت', _load)
          else if (items == null)
            const LinearProgressIndicator()
          else if (items.isEmpty)
            const Padding(padding: EdgeInsets.all(8), child: Text('هیچ پشوویەک بۆ ئەم ساڵە دانەنراوە'))
          else
            for (final h in items)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.celebration_rounded, color: attOrange),
                title: Text(h.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(AttendanceService.dmy(h.day)),
                trailing: IconButton(
                  tooltip: 'سڕینەوە',
                  icon: const Icon(Icons.delete_outline_rounded, color: attRed),
                  onPressed: () => _delete(h),
                ),
              ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(onPressed: _add, icon: const Icon(Icons.add_rounded), label: const Text('پشووی نوێ')),
          ),
        ]),
      ),
    );
  }
}
