// lib/screens/admin/fine_reasons_card.dart
//
// ⚖️ سەرپەرشتیار: لیستی هۆکارەکانی لێبڕین و بڕی هەر یەکێک. چاودێر تەنها لەم لیستە
// هەڵدەبژێرێت و بڕەکە ناگۆڕێت (سێرڤەر دەیپشکنێت).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../services/attendance_service.dart';
import '../attendance_widgets.dart';
import '../../widgets/att_alert.dart';

class FineReasonsCard extends StatefulWidget {
  const FineReasonsCard({super.key});

  @override
  State<FineReasonsCard> createState() => _FineReasonsCardState();
}

class _FineReasonsCardState extends State<FineReasonsCard> {
  List<FineReason>? _items;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final items = await AttendanceService.fineReasons(activeOnly: false);
      if (mounted) setState(() => _items = items);
    } catch (e) {
      debugPrint('⚠️ fine reasons: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _edit([FineReason? r]) async {
    final title = TextEditingController(text: r?.title ?? '');
    final amount = TextEditingController(text: r == null ? '' : '${r.amount.round()}');
    var active = r?.active ?? true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, set) => AttAlert(
            title: Text(r == null ? 'هۆکاری نوێی لێبڕین' : 'گۆڕینی بڕ و هۆکار'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: title,
                maxLength: 120,
                decoration: const InputDecoration(
                    labelText: 'هۆکار', hintText: 'بۆ نموونە: هێلەکی لەبەر نەکردووە', border: OutlineInputBorder()),
              ),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'بڕی لێبڕین (دینار)', border: OutlineInputBorder()),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('چالاک'),
                value: active,
                onChanged: (v) => set(() => active = v),
              ),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('پاشەکەوت')),
            ],
          ),
        ),
      ),
    );
    final a = num.tryParse(amount.text.trim());
    final t = title.text.trim();
    title.dispose();
    amount.dispose();
    if (ok != true || !mounted) return;
    if (t.length < 2 || a == null || a <= 0) {
      attSnack(context, 'هۆکار و بڕ بنووسە', ok: false);
      return;
    }
    try {
      await AttendanceService.saveFineReason(id: r?.id, title: t, amount: a, active: active);
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    }
  }

  Future<void> _delete(FineReason r) async {
    if (!await attConfirm(context, title: 'سڕینەوەی «${r.title}»؟')) return;
    try {
      await AttendanceService.deleteFineReason(r.id);
      _load();
    } catch (e) {
      // پێشتر بەکارهاتووە: لە جیاتی سڕینەوە ناچالاکی بکە
      if (mounted) attSnack(context, 'نەسڕایەوە؛ دەتوانیت ناچالاکی بکەیت', ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Row(children: [
            Icon(Icons.gavel_rounded, color: attRed),
            SizedBox(width: 8),
            Expanded(child: Text('هۆکار و بڕی لێبڕین', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg))),
          ]),
          const SizedBox(height: 4),
          Text(
            'بۆ گۆڕینی بڕ دەست لە هۆکارەکە بدە. چاودێر کاتی لێبڕین تەنها لەم لیستە هەڵدەبژێرێت و بڕەکە ناتوانێت بیگۆڕێت. '
            'بۆ حاڵەتی تر «هۆکاری تر» هەیە، بەڵام دەبێت ڕوونکردنەوە بنووسێت.',
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
          ),
          const SizedBox(height: 6),
          if (_error)
            attErrorView('نەتوانرا بار بکرێت', _load)
          else if (items == null)
            const LinearProgressIndicator()
          else if (items.isEmpty)
            Text('هێشتا هیچ هۆکارێک نییە', style: TextStyle(color: AppColors.muted))
          else
            for (final r in items)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.gavel_rounded, color: r.active ? attRed : AppColors.muted),
                title: Text(r.title,
                    style: TextStyle(
                        fontWeight: FontWeight.w700, decoration: r.active ? null : TextDecoration.lineThrough)),
                subtitle: Text('${AttendanceService.money(r.amount)} دینار${r.active ? '' : ' • ناچالاک'}'),
                onTap: () => _edit(r),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'گۆڕینی بڕ و ناو',
                    onPressed: () => _edit(r),
                    icon: const Icon(Icons.edit_rounded, color: attGreen),
                  ),
                  IconButton(
                    tooltip: 'سڕینەوە',
                    onPressed: () => _delete(r),
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                ]),
              ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: () => _edit(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('هۆکاری نوێ'),
            ),
          ),
        ]),
      ),
    );
  }
}
